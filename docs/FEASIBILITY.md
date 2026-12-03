# Faisabilité et état des tests — 3 décembre 2026

## Appareil et Mac vérifiés

| Élément | Résultat observé |
| --- | --- |
| Mac | Apple Silicon `arm64`, Apple clang 17 |
| iPhone USB | `iPhone4,1` (iPhone 4S), iOS 6.1.3, build 10B329 |
| Appairage USB | `idevicepair validate` : succès |
| Applications | Cydia apparaît dans l'inventaire `ideviceinstaller list --all` |
| Wi-Fi | `idevicediagnostics diagnostics All` : interface active et état `Success` |
| SSH sur USB | Connexion root réussie à travers `iproxy` |
| Jailbreak | `dpkg` indique l'architecture `iphoneos-arm`; MobileSubstrate 0.9.6301 est installé |
| Chaîne ARMv7 | `ld-classic`, SDK iOS 9.3, `ldid` et `dpkg-deb` utilisés avec succès ; binaire ARMv7, cible minimale iOS 6.0 |
| Paquet Cydia local | `com.legacydrop.app` 0.1.0 construit et installé sur l'iPhone 4S |
| Lancement | Processus natif lancé sur iOS 6.1.3 ; serveur TCP joignable sur le Wi-Fi |
| HTTPS | TLS 1.2 négocié sur le réseau local ; TLS 1.0 refusé après réglage de la version minimale |
| HTTP | Page web servie avec réponse 200 ; mauvais code refusé avec réponse 403 |
| Bonjour | Service `_legacydrop._tcp.local` nommé `iPhone` visible depuis le Mac |
| Client macOS | Application AppKit ARM64 compilée et lancée ; découverte Bonjour, envoi avec acceptation sur l'iPhone et téléchargement d'un fichier texte vérifiés |
| Tweak Photos | Paquet Theos/Logos ARMv7 compilé avec cible minimale iOS 6.0 et installé ; apparition dans Photos et partage non encore confirmés |
| Dépôt Cydia | Index `Packages`, `Packages.gz`, `Packages.bz2` et `Release` en ligne ; fichiers servis identiques aux fichiers locaux |
| Accès APT iOS 6 | La méthode `/usr/lib/apt/methods/https` de l'iPhone a téléchargé `Packages.gz` depuis GitHub Pages avec le SHA-256 attendu |

Le service SSH ancien n'annonce que les algorithmes de clé d'hôte `ssh-rsa` et `ssh-dss`. Une connexion a été préparée avec `ssh-rsa` et un fichier `known_hosts` séparé, car le port local 2222 a déjà servi à un autre appareil. Le propriétaire a confirmé le mot de passe SSH existant et la connexion root a réussi. Aucun mot de passe n'est enregistré dans ce projet. La source Cydia `https://rb7jx9kh85-prog.github.io/LegacyDrop/` a été ajoutée à `/etc/apt/sources.list.d/legacydrop.list` sur l'iPhone ; Cydia n'a pas encore été ouvert pour rafraîchir son catalogue.

## AirDrop natif

Le [guide Apple d'iOS 7](https://cdsassets.apple.com/live/6GJYWVAV/user/ma1681_iphone_ios7_user_guide.pdf) réserve AirDrop à l'iPhone 5 ou plus récent. [OpenDrop](https://github.com/seemoo-lab/opendrop/blob/master/README.md) indique que le protocole AirDrop dépend d'AWDL. [OWL](https://github.com/seemoo-lab/owl/blob/master/README.md) montre qu'une réimplémentation d'AWDL exige un accès Wi-Fi de bas niveau, notamment un mode moniteur actif et l'injection de trames. Rien dans ces sources ne démontre que la pile Wi-Fi et le firmware de cet iPhone 4S exposent ces capacités. La seule absence d'un bouton AirDrop ne permet pas non plus de conclure à une impossibilité matérielle absolue.

**Décision provisoire :** construire d'abord un protocole local sur le Wi-Fi ordinaire. Ne pas modifier le firmware Wi-Fi ni promettre une interopérabilité AirDrop native sans preuve et tests sur l'appareil. Les limites actuelles concernent au minimum le logiciel fourni par Apple; la part matérielle/firmware reste à établir expérimentalement.

## Transport prototype

Le [service Bonjour d'Apple](https://developer.apple.com/documentation/foundation/bonjour?language=objc) publie le prototype sur le réseau local. Le serveur utilise TCP et TLS 1.2, un certificat créé sur l'appareil, un code à six chiffres et une demande d'autorisation sur l'iPhone pour chaque envoi. La réponse au mauvais code est vérifiée. Un fichier texte de 36 octets envoyé par HTTPS puis par le client Mac a été accepté sur l'iPhone ; chaque copie retéléchargée avait le même SHA-256 que l'original (`7dc86b8c9f5887de95cc67c1268b401790eb3d18f7a4841eed5e4ff307459f51`). Le téléchargement par le client Mac a aussi été comparé à l'original. Aucun serveur distant n'est utilisé.

Le tweak tiers TLSFix 1.1 installé sur cet iPhone intercepte SecureTransport et traite les contextes serveur comme des clients TLS. Son code source actuel laisse les contextes serveur à la pile système, mais la version binaire installée ne contient pas cette correction. Le prototype retire la structure « shadow » de TLSFix du contexte serveur via son symbole exporté `sh_free`, sans désactiver TLSFix pour les autres apps. Ce contournement a été testé sur l'appareil avec TLSFix actif ; sa compatibilité avec d'autres versions de TLSFix demande encore un examen.

## Compilation

La [documentation Theos sur les cibles 32 bits](https://theos.dev/docs/32-bit-deployment) explique pourquoi un ancien éditeur de liens est nécessaire pour iOS 6. Le script `scripts/build-ios.sh` a produit un Mach-O ARMv7, minimum iOS 6.0, signé avec `ldid`, puis un paquet Debian `iphoneos-arm`. L'installation et le lancement ont été vérifiés sur l'iPhone 4S. La génération du certificat de la post-installation dépend actuellement de `/usr/bin/openssl`, installé depuis le paquet Cydia officiel sur cet appareil. Le paquet déclare `openssl` comme dépendance, mais la résolution de celle-ci depuis l'interface Cydia reste à vérifier. Le script `scripts/build-tweak.sh` compile aussi un tweak Photos optionnel ; son paquet est installé, mais le comportement dans Photos reste à vérifier.

## Tests qui restent à faire

- Transferts de photos, vidéos et autres formats, puis grands fichiers et plusieurs fichiers.
- Refus, annulation, reprise après erreur, pellicule, dossier Filza et intégrations iOS.
- Tests iOS 9, iPad 2, navigateurs modernes et désinstallation.
- Vérifier l'installation via l'interface Cydia et la résolution de la dépendance OpenSSL.

Les résultats de transfert ci-dessus concernent un petit fichier texte ; ils ne valident pas encore les autres types ni la fiabilité sur de gros fichiers.
