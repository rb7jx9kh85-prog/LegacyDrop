# LegacyDrop

Transfert local de fichiers pour anciens iPhone et iPad. Le développement commence par l'iPhone 4S sous iOS 6.1.3 connecté au Mac du propriétaire.

**État : prototype en cours de test, pas encore une version publique.** Un paquet local ARMv7 a été compilé et installé sur l'iPhone 4S sous iOS 6.1.3. L'application sert une page HTTPS sur le réseau local. La négociation TLS 1.2, la réponse HTTP, le refus d'un code incorrect et l'annonce Bonjour ont été observés. Les transferts complets et la confirmation sur l'appareil restent à valider. [État détaillé](docs/FEASIBILITY.md).

Il n'existe pas encore de source Cydia LegacyDrop ni de release GitHub. Le paquet local est généré dans `build/` par `./scripts/build-ios.sh`. Le client macOS se construit avec `./scripts/build-mac.sh` et produit `build/LegacyDrop-macOS-0.1.0.zip` ; son lancement et sa découverte Bonjour sur Apple Silicon ont été vérifiés, mais ses transferts attendent un test complet. Le tweak Photos expérimental se construit avec `./scripts/build-tweak.sh` et reste non installé sur l'appareil de test. `./scripts/build-repo.py` génère un dépôt APT local contenant les paquets présents dans `build/`.

Pour compiler le paquet iOS sur un autre Mac, placer un SDK iOS 9.3 dans `.toolchain/iPhoneOS9.3.sdk` ou définir `IOS_SDK` vers un SDK compatible. Le script vérifie également la présence de `ld-classic`, `ldid` et `dpkg-deb`.

## Utilisation du prototype

1. Ouvrir LegacyDrop sur l'iPhone et garder l'application au premier plan.
2. Depuis un appareil sur le même Wi-Fi, ouvrir l'adresse HTTPS affichée par l'application.
3. Vérifier l'empreinte SHA-256 du certificat affichée sur l'iPhone avant d'accepter l'exception de certificat dans le navigateur.
4. Saisir le code temporaire à six chiffres. Chaque transfert entrant demande une confirmation sur l'iPhone.

L'interface web permet de choisir plusieurs fichiers, d'afficher les fichiers présents et de les télécharger. Les fichiers reçus sont placés dans `/var/mobile/Media/LegacyDrop`, accessible depuis Filza. Les photos et vidéos reconnues sont copiées dans la pellicule.

## Direction technique

- Application native Objective-C, cible ARMv7 et iOS 6.0 minimum.
- Découverte des appareils par Bonjour sur un réseau Wi-Fi local, avec saisie manuelle de l'adresse en secours.
- Transferts avec acceptation explicite, authentification et chiffrement avant toute publication.
- Intégrations Photos, Filza et SpringBoard après validation du protocole et des transferts de base.
- AirDrop natif seulement si un chemin AWDL fiable est démontré sur l'appareil, sans modification du firmware Wi-Fi.

Le serveur dépend encore de la présence de `/usr/bin/openssl` à l'installation pour créer son certificat et fonctionne seulement pendant que l'application est au premier plan. Le tweak Photos est compilé mais son comportement réel reste à vérifier. L'intégration de réception côté Mac, la reprise de transfert et les essais iOS 9 restent à faire avant une publication stable.

Les résultats réels, les limites et les sources figurent dans [l'analyse de faisabilité](docs/FEASIBILITY.md).
