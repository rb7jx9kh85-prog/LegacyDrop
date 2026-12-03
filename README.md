# LegacyDrop

Transfert local de fichiers pour anciens iPhone et iPad. Le développement commence par l'iPhone 4S sous iOS 6.1.3 connecté au Mac du propriétaire.

**État : préversion expérimentale.** Un paquet ARMv7 est installé sur l'iPhone 4S sous iOS 6.1.3. L'application sert une page HTTPS sur le réseau local. La négociation TLS 1.2, le refus d'un code incorrect et l'annonce Bonjour ont été observés. Un petit fichier texte a été envoyé depuis le Mac avec acceptation sur l'iPhone, puis téléchargé sur le Mac avec contenu identique. [État détaillé](docs/FEASIBILITY.md).

Source Cydia expérimentale : **https://rb7jx9kh85-prog.github.io/LegacyDrop/**. Dans Cydia, ouvrir Sources, Modifier, Ajouter et saisir cette adresse. Le téléchargement HTTPS de l'index par la méthode APT de l'iPhone 4S iOS 6.1.3 a été vérifié ; l'installation depuis l'interface Cydia attend encore un essai. Installer d'abord `LegacyDrop`, puis le tweak `LegacyDrop Photos Integration` seulement si l'on souhaite essayer le partage depuis Photos.

Le paquet local est généré dans `build/` par `./scripts/build-ios.sh`. Le client macOS se construit avec `./scripts/build-mac.sh` et produit `build/LegacyDrop-macOS-0.1.0.zip` ; son lancement, sa découverte Bonjour et un aller-retour d'un fichier texte ont été vérifiés sur Apple Silicon. Le tweak Photos expérimental se construit avec `./scripts/build-tweak.sh` et est installé sur l'appareil de test ; son apparition dans le menu Photos reste à confirmer. `./scripts/build-repo.py` génère le dépôt APT publié sur GitHub Pages.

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

Le serveur dépend encore de la présence de `/usr/bin/openssl` à l'installation pour créer son certificat et fonctionne seulement pendant que l'application est au premier plan. Le tweak Photos est installé mais son comportement réel reste à vérifier. Les transferts de photos et vidéos, l'intégration de réception côté Mac, la reprise de transfert et les essais iOS 9 restent à faire avant une publication stable.

Les résultats réels, les limites et les sources figurent dans [l'analyse de faisabilité](docs/FEASIBILITY.md).
