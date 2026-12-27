import NetworkExtension

/// Only proves that the extension starts: no real traffic is routed through it.
class Provider: NEPacketTunnelProvider {
    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: "127.0.0.1")
        let ip = NEIPv4Settings(addresses: ["10.111.222.2"], subnetMasks: ["255.255.255.0"])
        ip.includedRoutes = [NEIPv4Route(destinationAddress: "10.111.222.0", subnetMask: "255.255.255.0")]
        settings.ipv4Settings = ip
        setTunnelNetworkSettings(settings, completionHandler: completionHandler)
    }
    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) { completionHandler() }
    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) { completionHandler?(Data("ok".utf8)) }
}
