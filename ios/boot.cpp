// Запускает геопозицию при старте приложения. Подменяет пустой dummy.cpp.
extern "C" void ghoul_geo_boot(void);
__attribute__((constructor)) static void ghoul_boot() { ghoul_geo_boot(); }
