# LegacyDrop

Transfert local de fichiers pour anciens iPhone et iPad. Le développement commence par l'iPhone 4S sous iOS 6.1.3 connecté au Mac du propriétaire.

Le projet est en phase d'analyse et de validation matérielle. Aucun paquet installable ni transfert sécurisé n'est encore disponible. [État des vérifications](docs/FEASIBILITY.md).

## Direction technique

- Application native Objective-C, cible ARMv7 et iOS 6.0 minimum.
- Découverte des appareils par Bonjour sur un réseau Wi-Fi local, avec saisie manuelle de l'adresse en secours.
- Transferts avec acceptation explicite, authentification et chiffrement avant toute publication.
- Intégrations Photos, Filza et SpringBoard après validation du protocole et des transferts de base.
- AirDrop natif seulement si un chemin AWDL fiable est démontré sur l'appareil, sans modification du firmware Wi-Fi.

Les résultats réels, les limites et les sources figurent dans [l'analyse de faisabilité](docs/FEASIBILITY.md).
