import NetworkExtension
import Darwin
import LibXray

final class Provider: NEPacketTunnelProvider {

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let conf = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration ?? [:]
        guard let link = conf["link"] as? String, !link.isEmpty else {
            completionHandler(fail("Не выбран сервер"))
            return
        }
        let bypass = (conf["bypass"] as? Bool) ?? true

        var outbound: [String: Any]
        do { outbound = try parse(link) } catch { completionHandler(error); return }

        guard let serverIP = pinAddress(&outbound) else {
            completionHandler(fail("Не удалось найти адрес сервера"))
            return
        }

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: serverIP)
        let v4 = NEIPv4Settings(addresses: ["198.18.0.1"], subnetMasks: ["255.255.255.0"])
        v4.includedRoutes = [NEIPv4Route.default()]
        if !serverIP.contains(":") {
            v4.excludedRoutes = [NEIPv4Route(destinationAddress: serverIP, subnetMask: "255.255.255.255")]
        }
        settings.ipv4Settings = v4
        let v6 = NEIPv6Settings(addresses: ["fd00:7a70::2"], networkPrefixLengths: [64])
        v6.includedRoutes = [NEIPv6Route.default()]
        settings.ipv6Settings = v6
        let dns = NEDNSSettings(servers: ["1.1.1.1", "8.8.8.8"])
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = 1400

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self = self else { return }
            if let error = error { completionHandler(error); return }
            guard let fd = self.tunnelFD() else {
                completionHandler(self.fail("Не найден интерфейс туннеля"))
                return
            }
            do {
                let json = try self.config(outbound, fd: fd, bypass: bypass)
                _ = try self.invoke("runXray", ["xrayJson": json])
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        _ = try? invoke("stopXray", [:])
        completionHandler()
    }

    private func fail(_ text: String) -> NSError {
        return NSError(domain: "ZPRVPN", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    // Единственная точка входа libXray: JSON туда, JSON обратно
    private func invoke(_ method: String, _ payload: [String: Any]) throws -> Any? {
        let req: [String: Any] = ["apiVersion": 3, "method": method, "payload": payload]
        let data = try JSONSerialization.data(withJSONObject: req)
        guard let text = String(data: data, encoding: .utf8), let c = strdup(text) else {
            throw fail("Ошибка запроса к ядру")
        }
        defer { free(c) }
        guard let r = CGoInvoke(c) else { throw fail("Ядро не ответило") }
        defer { CGoFree(r) }
        let answer = String(cString: r)
        guard let obj = try JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any] else {
            throw fail("Непонятный ответ ядра")
        }
        if (obj["success"] as? Bool) != true {
            throw fail((obj["error"] as? String) ?? "Ошибка ядра")
        }
        return obj["data"]
    }

    private func parse(_ link: String) throws -> [String: Any] {
        let data = try invoke("convertShareLinksToXrayJson", ["text": link]) as? [String: Any]
        guard let list = data?["outbounds"] as? [[String: Any]], var first = list.first else {
            throw fail("Ссылка не распознана")
        }
        first.removeValue(forKey: "sendThrough")
        first["tag"] = "proxy"
        return first
    }

    // Заменяет имя сервера на IP (чтобы не зависеть от DNS внутри туннеля), имя остаётся в SNI и Host
    private func pinAddress(_ outbound: inout [String: Any]) -> String? {
        guard var settings = outbound["settings"] as? [String: Any] else { return nil }
        var host = ""
        var ip = ""
        if let a = settings["address"] as? String {
            host = a
            guard let r = resolve(a) else { return nil }
            ip = r
            settings["address"] = ip
        } else {
            for key in ["vnext", "servers"] {
                if var list = settings[key] as? [[String: Any]], !list.isEmpty, let a = list[0]["address"] as? String {
                    host = a
                    guard let r = resolve(a) else { return nil }
                    ip = r
                    list[0]["address"] = ip
                    settings[key] = list
                    break
                }
            }
        }
        if ip.isEmpty { return nil }
        outbound["settings"] = settings

        if host != ip, var stream = outbound["streamSettings"] as? [String: Any] {
            if (stream["security"] as? String) == "tls" {
                var tls = (stream["tlsSettings"] as? [String: Any]) ?? [:]
                if ((tls["serverName"] as? String) ?? "").isEmpty { tls["serverName"] = host }
                stream["tlsSettings"] = tls
            }
            for key in ["xhttpSettings", "wsSettings", "httpupgradeSettings"] {
                if var t = stream[key] as? [String: Any], ((t["host"] as? String) ?? "").isEmpty {
                    t["host"] = host
                    stream[key] = t
                }
            }
            outbound["streamSettings"] = stream
        }
        return ip
    }

    private func resolve(_ host: String) -> String? {
        var hints = addrinfo()
        hints.ai_family = AF_UNSPEC
        hints.ai_socktype = SOCK_STREAM
        var res: UnsafeMutablePointer<addrinfo>?
        let name = host.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        guard getaddrinfo(name, nil, &hints, &res) == 0, let first = res else { return nil }
        defer { freeaddrinfo(res) }
        var found6: String?
        var cur: UnsafeMutablePointer<addrinfo>? = first
        while let p = cur {
            var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            if getnameinfo(p.pointee.ai_addr, p.pointee.ai_addrlen, &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 {
                let s = String(cString: buf)
                if p.pointee.ai_family == AF_INET { return s }
                if found6 == nil { found6 = s }
            }
            cur = p.pointee.ai_next
        }
        return found6
    }

    // Дескриптор utun, созданного системой для этого расширения
    private func tunnelFD() -> Int32? {
        var buf = [CChar](repeating: 0, count: 64)
        for fd in Int32(0)...Int32(1024) {
            var len = socklen_t(buf.count)
            // 2 = SYSPROTO_CONTROL, 2 = UTUN_OPT_IFNAME
            if getsockopt(fd, 2, 2, &buf, &len) == 0, String(cString: buf).hasPrefix("utun") {
                return fd
            }
        }
        return nil
    }

    private func config(_ proxy: [String: Any], fd: Int32, bypass: Bool) throws -> String {
        var rules: [[String: Any]] = [["type": "field", "ip": ["geoip:private"], "outboundTag": "direct"]]
        if bypass {
            let domains: [String] = [
                "geosite:category-ru", "regexp:\\.ru$", "regexp:\\.su$", "regexp:\\.xn--p1ai$",
                "domain:vk.com", "domain:userapi.com", "domain:vkuser.net", "domain:vk-cdn.net",
                "domain:yandex.net", "domain:yastatic.net"
            ]
            rules.append(["type": "field", "domain": domains, "outboundTag": "direct"])
            rules.append(["type": "field", "ip": ["geoip:ru"], "outboundTag": "direct"])
        }
        // Остальной IPv6 закрываем: приложения сами переходят на IPv4
        rules.append(["type": "field", "ip": ["::/0"], "outboundTag": "block"])

        let sniffing: [String: Any] = ["enabled": true, "destOverride": ["http", "tls", "quic"], "routeOnly": true]
        let tun: [String: Any] = [
            "tag": "tun", "protocol": "tun",
            "settings": ["name": "utun", "MTU": 1400],
            "sniffing": sniffing
        ]
        let env: [String: String] = [
            "xray.tun.fd": String(fd),
            "xray.location.asset": Bundle.main.resourcePath ?? Bundle.main.bundlePath
        ]
        let conf: [String: Any] = [
            "log": ["loglevel": "warning"],
            "env": env,
            "inbounds": [tun],
            "outbounds": [proxy, ["tag": "direct", "protocol": "freedom"], ["tag": "block", "protocol": "blackhole"]],
            "routing": ["domainStrategy": "AsIs", "rules": rules]
        ]
        let data = try JSONSerialization.data(withJSONObject: conf)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}
