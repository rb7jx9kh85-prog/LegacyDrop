# Faisabilité et état des tests — 3 décembre 2026

## Appareil et Mac vérifiés

| Élément | Résultat observé |
| --- | --- |
| Mac | Apple Silicon `arm64`, Apple clang 17 |
| iPhone USB | `iPhone4,1` (iPhone 4S), iOS 6.1.3, build 10B329 |
| Appairage USB | `idevicepair validate` : succès |
| Applications | Cydia apparaît dans l'inventaire `ideviceinstaller list --all` |
| Wi-Fi | `idevicediagnostics diagnostics All` : interface active et état `Success` |
| SSH sur USB | Le service sur le port 22 répond à travers `iproxy`; authentification root requise |
| Chaîne ARMv7 | `ld-classic`, SDK iOS 9.3, `ldid` et `dpkg-deb` présents sur le Mac, compilation de LegacyDrop encore à vérifier |

Le service SSH ancien n'annonce que les algorithmes de clé d'hôte `ssh-rsa` et `ssh-dss`. Une connexion a été préparée avec `ssh-rsa` et un fichier `known_hosts` séparé, car le port local 2222 a déjà servi à un autre appareil. L'authentification par clé n'a pas abouti. Aucun mot de passe n'a été demandé dans le chat ou enregistré dans ce projet.

## AirDrop natif

Le [guide Apple d'iOS 7](https://cdsassets.apple.com/live/6GJYWVAV/user/ma1681_iphone_ios7_user_guide.pdf) réserve AirDrop à l'iPhone 5 ou plus récent. [OpenDrop](https://github.com/seemoo-lab/opendrop/blob/master/README.md) indique que le protocole AirDrop dépend d'AWDL. [OWL](https://github.com/seemoo-lab/owl/blob/master/README.md) montre qu'une réimplémentation d'AWDL exige un accès Wi-Fi de bas niveau, notamment un mode moniteur actif et l'injection de trames. Rien dans ces sources ne démontre que la pile Wi-Fi et le firmware de cet iPhone 4S exposent ces capacités. La seule absence d'un bouton AirDrop ne permet pas non plus de conclure à une impossibilité matérielle absolue.

**Décision provisoire :** construire d'abord un protocole local sur le Wi-Fi ordinaire. Ne pas modifier le firmware Wi-Fi ni promettre une interopérabilité AirDrop native sans preuve et tests sur l'appareil. Les limites actuelles concernent au minimum le logiciel fourni par Apple; la part matérielle/firmware reste à établir expérimentalement.

## Transport prévu

Le [service Bonjour d'Apple](https://developer.apple.com/documentation/foundation/bonjour?language=objc) fournit la publication et la découverte de services sur le réseau local. Une connexion TCP sur le même Wi-Fi, y compris un réseau sans Internet, constitue la première voie à valider. L'adresse IP manuelle servira quand mDNS est filtré. Le protocole de transfert devra vérifier les tailles et noms, demander l'accord avant réception et protéger le contenu par un canal authentifié et chiffré. Aucun serveur distant n'est requis pour ces transferts.

## Compilation

La [documentation Theos sur les cibles 32 bits](https://theos.dev/docs/32-bit-deployment) explique pourquoi un ancien éditeur de liens est nécessaire pour iOS 6. Le Mac dispose de `ld-classic` et d'un SDK iOS 9.3 préparé dans le projet Legacy AI. Ces outils sont utilisables comme point de départ, mais un binaire LegacyDrop ARMv7, son paquet Cydia et son lancement réel n'ont pas encore été vérifiés.

## Tests qui restent à faire

- Authentification SSH root pour examiner le système jailbreaké et installer un paquet de test.
- Compilation et contrôle Mach-O ARMv7, cible minimale iOS 6.0 et dépendances.
- Découverte Bonjour entre le Mac et l'iPhone.
- Transferts chiffrés et authentifiés dans les deux sens, puis photos, vidéos et autres fichiers.
- Acceptation, annulation, reprise après erreur, pellicule, dossier Filza et intégrations iOS.
- Tests iOS 9, iPad 2, navigateurs modernes et désinstallation.

Aucune fonctionnalité de transfert n'est présentée ici comme testée.
