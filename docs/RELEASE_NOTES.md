# LegacyDrop 0.1.0 — préversion expérimentale

Cette préversion contient l'application iOS ARMv7, le tweak Photos optionnel et le client macOS Apple Silicon. Source Cydia : https://rb7jx9kh85-prog.github.io/LegacyDrop/

Vérifié sur iPhone 4S iOS 6.1.3 : installation locale de l'application, lancement, serveur HTTPS TLS 1.2, refus d'un code incorrect, annonce Bonjour et téléchargement de l'index Cydia par la méthode HTTPS d'APT. Vérifié sur Mac Apple Silicon : lancement et découverte Bonjour.

Les transferts complets, l'acceptation sur l'iPhone, l'installation depuis l'interface Cydia, le tweak Photos et iOS 9 restent à tester. N'utilisez pas cette préversion comme unique copie de fichiers importants. Le serveur doit rester au premier plan sur l'iPhone. L'installation de l'application dépend du paquet Cydia `openssl` pour créer un certificat local propre à l'appareil.

`com.legacydrop.app_0.1.0_iphoneos-arm.deb` : application iOS. `com.legacydrop.share_0.1.0_iphoneos-arm.deb` : tweak Photos optionnel. `LegacyDrop-macOS-0.1.0.zip` : application macOS Apple Silicon.
