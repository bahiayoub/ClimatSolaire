# Climat et énergie solaire

Application iOS native (SwiftUI) réalisée pour le module **SAM9DNAR — Développement nomade natif**
(M2, Université d'Orléans, 2026-2027).

**Auteurs :** Ayoub Bahi et Mounir Lukili

Pour un lieu choisi par l'utilisateur, l'application répond à quatre questions :

| Onglet | Question | Données |
|---|---|---|
| Réchauffement | De combien la température moyenne a-t-elle augmenté depuis 1981 ? | NASA POWER (T2M mensuel) |
| Production | Combien un toit produirait-il en énergie solaire ? | NASA POWER (ALLSKY_SFC_SW_DWN) |
| Rentabilité | En combien d'années une installation serait-elle rentabilisée ? | CRE (data.gouv.fr) + NASA POWER |
| Feux | Y a-t-il eu des feux autour de ce lieu sur une période donnée ? | NASA FIRMS (VIIRS NOAA-20) |

En plus, un onglet d'accueil **« Mon lieu »** réunit les 4 réponses en un coup d'œil et permet de
**partager une fiche du lieu** en image (voir « Fonctionnalité supplémentaire »).

## Environnement

- **Interface :** SwiftUI (aucun storyboard).
- **Xcode 27.2** (nouveau format de projet `project.xcproj` et dossiers synchronisés : un fichier ajouté
  dans un dossier rejoint automatiquement sa cible). Le projet ne s'ouvre pas avec Xcode 26.
- **Swift :** compilateur Swift 6, en mode de langage **Swift 5** (`SWIFT_VERSION = 5.0`), avec
  l'isolation par défaut sur le `MainActor` (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`) et
  `SWIFT_APPROACHABLE_CONCURRENCY = YES`.
- **iOS minimum :** 18.0 (iPhone et iPad).
- **Bibliothèques :** uniquement celles d'Apple (SwiftUI, Observation, MapKit, Core Location,
  Swift Charts, CryptoKit, Swift Testing). Aucune dépendance externe.

## Compiler et lancer

1. Cloner le dépôt et ouvrir `ClimatSolaire.xcodeproj` avec Xcode 27.
2. **Clé NASA FIRMS** (nécessaire seulement pour l'onglet Feux) :
   - demander une clé gratuite (« MAP_KEY ») sur <https://firms.modaps.eosdis.nasa.gov/api/map_key/> ;
   - copier le modèle : `cp Secrets.example.xcconfig Secrets.xcconfig` ;
   - dans `Secrets.xcconfig`, remplacer `VOTRE_CLE` par la clé.
3. Choisir un simulateur iPhone (ou iPad) et lancer avec **⌘R**.
4. Tests : **⌘U**, ou dans le navigateur de tests (⌘6) lancer la cible `ClimatSolaireTests`.

Sans clé, l'application fonctionne normalement ; l'onglet Feux affiche un message expliquant comment
ajouter la clé.

### Sécurité de la clé

Aucune clé d'API n'est écrite dans le dépôt :

- `Config.xcconfig` (versionné) est la configuration du projet ; il inclut `Secrets.xcconfig`
  s'il existe (`#include?`) ;
- `Secrets.xcconfig` (**exclu par `.gitignore`**) contient `FIRMS_MAP_KEY` ;
- `Info.plist` contient `FIRMSMapKey = $(FIRMS_MAP_KEY)` : la valeur est injectée à la compilation ;
- `Config/Secrets.swift` la lit avec `Bundle.main.object(forInfoDictionaryKey:)` et renvoie `nil` si
  elle est absente.

Les autres API (NASA POWER, data.gouv.fr, Nominatim) sont publiques et sans clé.

## Architecture

MVVM, avec des services injectables pour pouvoir tester sans réseau :

```
ClimatSolaire/
├── Calculations/   Calculs purs, sans SwiftUI ni réseau (ClimateMath, SolarMath, PaybackMath, FireMath)
├── Common/         Composants partagés (LoadState, StateView, SourceFooter, CacheToast,
│                   HeroCard, SheetButton, TileGrid)
├── Config/         Constantes (toutes les hypothèses) et lecture de la clé (Secrets)
├── Models/         Place
├── Networking/     APIClient générique, HTTPClient (protocole), NetworkError, RateLimiter
├── Services/       Accès aux API derrière des protocoles (PowerService, NominatimService,
│                   TariffService, FireService, LocationManager) + PowerCache
├── Stores/         État partagé entre écrans (lieu choisi, favoris, installation)
├── ViewModels/     Un @Observable par écran (Overview, Warming, Solar, Payback, Fire, PlacePicker,
│                   PlaceSearch)
└── Views/          Vues SwiftUI passives
```

- Chaque ViewModel est une classe `@MainActor @Observable` dont l'état est `private(set)` ;
  ses services sont passés à l'initialiseur (`init(service: (any P)? = nil)`), avec le vrai service
  par défaut.
- Chaque écran passe par `StateView`, qui gère les quatre cas : aucun lieu, chargement, erreur avec
  « Réessayer », contenu.
- Le chargement est lancé par `.task(id:)` : changer de lieu ou de réglage annule automatiquement la
  requête précédente.
- `TabView` à la racine, une `NavigationStack` par onglet ; barre latérale possible sur iPad
  (`.sidebarAdaptable`).

### Choix du lieu et favoris

Recherche par nom (Nominatim, au plus 1 requête/s grâce à `RateLimiter`), appui long sur une carte,
ou position de l'appareil (proposée par défaut au lancement si l'utilisateur l'autorise). Les favoris
sont enregistrés en JSON dans `UserDefaults`.

### Cache des données NASA POWER

`PowerCache` est un **`actor`** à deux niveaux :

1. un dictionnaire en mémoire (le plus rapide) ;
2. des fichiers dans le répertoire `Caches` de l'application (les données survivent au redémarrage) ;
   le nom du fichier est le hachage SHA-256 de l'URL.

Pourquoi un `actor` plutôt que `NSCache` : `NSCache` ne garde les données qu'en mémoire et peut les
vider à tout moment, alors que les données climatiques ne changent pas et méritent d'être conservées
sur disque. L'`actor` protège aussi le dictionnaire `inFlight` : si la même requête est déjà en cours,
le second appel attend son résultat au lieu d'en lancer une autre. Les coordonnées sont arrondies à
2 décimales (~1 km ; la grille POWER fait ~50 km), donc deux lieux très proches partagent la même
entrée. Un message « Données en cache » s'affiche quand la réponse vient du cache.

## Fonctionnalités et méthodes

### 1. Réchauffement

Températures moyennes mensuelles à 2 m (`T2M`, temporalité `monthly`) depuis 1981. La moyenne
annuelle est celle fournie par la NASA (mois « 13 ») ; une année incomplète est ignorée.
Deux mesures sont affichées :

- la hausse sur toute la période, lue sur la **droite de tendance** (régression linéaire par moindres
  carrés), moins sensible qu'une différence entre deux années isolées ;
- l'écart entre la moyenne des 10 dernières années et celle des 10 premières.

### 2. Production

Production mensuelle = puissance crête (kWc) × ensoleillement (kWh/m²/jour) × jours du mois ×
ratio de performance. L'installation se saisit en kWc **ou** en m² et elle est partagée avec
l'onglet Rentabilité.

Le « productible » affiché (kWh par kWc et par an) se compare directement à **PVGIS** (Commission
européenne). Comparaison à Orléans (47,903 ; 1,909), 1 kWc, 20 % de pertes système, PVGIS 5.3
(base PVGIS-SARAH3) :

| | Ensoleillement (kWh/m²/an) | Production (kWh/kWc/an) |
|---|---|---|
| **ClimatSolaire** (NASA POWER, plan horizontal, PR 0,80) | 1 258 | **1 007** |
| PVGIS, panneaux à plat (0°) | 1 247 | 911 |
| PVGIS, inclinaison et orientation optimales (38°, plein sud) | 1 452 | 1 078 |

- L'**ensoleillement** NASA POWER est quasi identique à celui de PVGIS sur plan horizontal (écart
  inférieur à 1 %) : la donnée d'entrée est fiable.
- Notre **production** se situe entre les deux cas PVGIS, à 7 % sous l'installation optimale. Le
  modèle n'applique que le ratio de performance (20 % de pertes), alors que PVGIS ajoute les pertes
  dues à la température et à l'angle d'incidence (27 % au total à plat) ; cela compense en partie le
  fait de ne pas incliner les panneaux. L'ordre de grandeur est donc réaliste pour un toit
  ordinaire, sans surestimer un toit idéal.

### 3. Rentabilité

Simulation année par année sur 25 ans :

- économie = production autoconsommée × prix du kWh (qui augmente chaque année) ;
- vente = surplus × tarif de rachat (seulement pendant les 20 ans du contrat, indexé) ;
- la production baisse chaque année (vieillissement des panneaux) ;
- le temps de retour est interpolé dans l'année où le gain cumulé dépasse l'investissement.

Le prix du kWh vient de la CRE : jeu « Historique des tarifs réglementés de vente d'électricité pour
les consommateurs résidentiels », fichier « Option Base », lu avec l'API tabulaire de data.gouv.fr
(filtre côté serveur sur la puissance souscrite). Le tarif retenu est celui sans date de fin.
L'utilisateur peut saisir le prix de son devis, son taux d'autoconsommation et la hausse annuelle du
prix de l'électricité.

### 4. Feux

API « area » de NASA FIRMS, capteur VIIRS du satellite NOAA-20 (pixels de 375 m) :

- **Zone :** carré de ± N km autour du lieu. Un degré de latitude mesure 111,32 km, un degré de
  longitude 111,32 × cos(latitude) km. On ne garde ensuite que les détections situées dans le cercle.
- **Période :** au plus 31 jours. FIRMS accepte au plus 5 jours par requête : la période est
  découpée en tranches de 5 jours, envoyées **en parallèle** avec un `TaskGroup` (au plus 7 requêtes,
  très loin du quota de 5 000 requêtes par 10 minutes).
- **NRT ou SP :** `/api/data_availability` indique jusqu'à quelle date les données définitives (SP)
  existent. Une tranche qu'elles couvrent les utilise, sinon on prend le quasi temps réel (NRT).
- **Affichage :** nombre de détections, jours touchés, jour le plus actif, feu le plus puissant (FRP en
  MW), carte avec un `MapCircle` par détection (couleur = confiance, taille = FRP, limité aux 300 plus
  puissantes), histogramme par jour et filtre par confiance.
- Un avertissement rappelle qu'**une détection est un pixel anormalement chaud, pas forcément un
  incendie** (brûlage agricole, torchère, site industriel…).

## Fonctionnalité supplémentaire : « Mon lieu » et fiche partageable

- **Accueil « Mon lieu » :** 4 grandes tuiles (réchauffement, production, temps de retour, feux),
  chacune avec un mini-visuel ; toucher une tuile ouvre l'onglet détaillé. `OverviewModel` ne
  refait aucun calcul : il réutilise les 4 view models des fonctionnalités. Les 4 chargements sont
  lancés en parallèle (une `.task(id:)` par fonctionnalité, annulée si le lieu change).
- **Fiche partageable :** la fiche du lieu (bandes climatiques + 4 réponses + sources) est dessinée
  en image avec `ImageRenderer`, puis partagée avec `ShareLink` (Messages, Mail, Photos…).

## Interface

- Chaque onglet s'ouvre sur une **carte « héros »** (`HeroCard`) : un visuel propre à la
  fonctionnalité (**bandes du réchauffement** d'Ed Hawkins, une bande par année du bleu au rouge ;
  soleil animé ; anneau du temps de retour ; carte des feux), puis le chiffre clé et la réponse en
  une phrase.
- Écrans allégés : réglages et explications de méthode s'ouvrent dans une feuille (`SheetButton`)
  dont la ligne affiche un résumé des valeurs choisies.
- Tuiles en verre dépoli, chiffres animés (`contentTransition(.numericText())`), retours haptiques
  (`sensoryFeedback`), 2 colonnes sur iPhone et 4 sur iPad, largeur de lecture limitée sur iPad.

## Hypothèses

Toutes les hypothèses sont regroupées dans `Config/Constants.swift` et rappelées dans l'application
(bouton ⓘ, écran « Sources et hypothèses »).

| Hypothèse | Valeur | Source / justification |
|---|---|---|
| Ratio de performance | 0,80 | Pertes usuelles : onduleur, câbles, température, salissures |
| Rendement des modules | 20 % | Sert à convertir m² ↔ kWc |
| Orientation | Plan horizontal | Donnée NASA POWER ; estimation prudente |
| Prix d'installation | 1 kWc : 3 200 €/kWc · 3 kWc : 2 500 · 6 kWc : 2 000 · 9 kWc : 1 800 (interpolé) | Baromètres de devis 2025-2026 |
| Tarif de rachat du surplus | 1,1 c€/kWh HT, contrat de 20 ans, +2 %/an | Arrêté du 1er juin 2026, en vigueur depuis le 5 juin 2026 ; prime à l'autoconsommation supprimée |
| Tarif d'électricité | Tarif Bleu, option Base, 6 kVA | CRE, via data.gouv.fr (lu en direct) |
| Autoconsommation par défaut | 50 % | Modifiable dans l'application |
| Hausse du prix de l'électricité | +3 %/an | Modifiable (0 à 8 %) |
| Vieillissement des panneaux | −0,5 %/an | — |
| Durée étudiée | 25 ans | — |

## Sources des données

- **NASA POWER** — <https://power.larc.nasa.gov> (températures, ensoleillement)
- **NASA FIRMS** — <https://firms.modaps.eosdis.nasa.gov> (détections de feux)
- **CRE / data.gouv.fr** — tarifs réglementés de vente d'électricité
- **Arrêté tarifaire du 1er juin 2026** — tarif de rachat du surplus photovoltaïque
- **Nominatim / OpenStreetMap** — recherche de lieux, © contributeurs OpenStreetMap (ODbL)
- **Apple MapKit** — cartes
- **PVGIS** — <https://re.jrc.ec.europa.eu/pvg_tools/fr/> (comparaison de la production)

Chaque écran cite sa source en bas de page ; l'écran « Sources et hypothèses » les rassemble avec
leurs liens.

## Tests

46 tests (Swift Testing) dans la cible `ClimatSolaireTests`, sans accès réseau grâce à
`MockHTTPClient` :

- calculs purs : tendance et moyennes (F1), production (F2), rentabilité (F3), bbox, découpage des
  périodes, lecture du CSV FIRMS, choix NRT/SP et statistiques (F4) ;
- services : décodage des réponses NASA POWER, Nominatim, CRE et FIRMS, utilisation du cache,
  gestion des erreurs (codes HTTP, absence de réseau, annulation, clé FIRMS refusée).
