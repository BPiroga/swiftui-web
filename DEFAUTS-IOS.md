# Profil iOS : écarts constatés avec un vrai iPhone

Relevé du 24 décembre 2026, sur une app SwiftUI complète (onglets, navigation, feuilles, plein écran, recherche, formulaire, graphique), comparée au simulateur iPhone 17 au format 402 × 874. Durées en millisecondes.

## Corrigé dans cette branche

- `LabelStyle` qui recompose un `Label` : récursion sans fin (`API/Label.swift`).
- `safeAreaInset` : récursion quand un champ prend le focus pendant la création de l'inset.
- `ShapeStyle` écrit par l'app : couleur appliquée aussi au texte.
- `fullScreenCover` : marges de l'écran respectées.
- Marges d'écran à encoche fixées par la page (`data-safe-top`, `data-safe-bottom`).
- Sous-titre et grand titre arrondi ; police arrondie de remplacement quand le système n'en a pas.
- Dates, nombres et mots du système dans la langue du lecteur.
- `@FocusState` posé pendant l'apparition d'une feuille : le champ prend le focus une fois placé.
- `.id(_:)` changé sous une animation : la transition se joue.
- `refreshable` : la roue se place sous les boutons de la barre, au-dessus du grand titre.
- SwiftData : les enregistrements automatiques sont écrits ensemble, quand le travail en cours est fini.
- `data-device="iphone"` : style iPhone 17 sur une page sans marges d'écran (navigateur d'un téléphone).

## Bloquant

- [x] **Aucun défilement dans une présentation.** `Runtime.scrollableNodes(at:)` (`Runtime/ScrollNodes.swift`) ne parcourt que `root.layoutChildren`, alors que `interactiveNode(at:)` consulte d'abord `presentationHit(at:)`. Dans une feuille rien ne bouge ; dans un `fullScreenCover`, c'est la page de fond qui défile.

## Animations et gestes

- [x] Feuille : ouverture (≈ 470 sur iPhone) et fermeture (≈ 530 à 700) instantanées.
- [x] Feuille : pas de geste pour redimensionner ou fermer, pas de poignée.
- [x] `presentationDetents([.medium, .large])` s'ouvre en grand ; la liaison `selection` n'a pas d'effet ; pas d'interaction avec l'arrière-plan.
- [x] `fullScreenCover` : ouverture (≈ 500) et fermeture (≈ 370) instantanées.
- [x] `.transition(.push(from:))` : remplacement instantané (≈ 800).
- [x] `ScrollView` : pas de rebond en haut ni en bas ; `refreshable` se relâche sans ressort.
- [x] Élan trop court : distance parcourue bien inférieure pour le même geste. Reste : le rebond d'une page plus courte que l'écran est plus bref (≈ 1000 au lieu de ≈ 2700).
- [x] `NavigationStack` : pas de retour par le bord gauche ; barres superposées pendant le retour.
- [x] Grand titre : reste à moitié effacé si le contenu est court, au lieu de se caler replié ou déplié.
- [x] `searchable(placement: .navigationBarDrawer)` : champ placé en bas, sans animation, titre et boutons masqués.
- [x] `confirmationDialog` : sans animation et mal placé par rapport au bouton.
- [x] `TabView` : la capsule de sélection ne s'anime pas.
- [x] L'effet de survol reste collé après un toucher ; anneau de focus visible sur écran tactile.

## Performance (version optimisée)

- [ ] Mise en page complète à chaque image animée : 10 à 13 ms, plus ≈ 10 ms de dessin, soit 35 à 45 images par seconde. Partiel : elle est évitée au défilement et pendant les mouvements de feuille (médianes 4 à 19 ms) ; une feuille en verre qui s'ouvre reste à ≈ 29 ms sans carte graphique, à cause du flou.
- [x] `HoverNodes.swift:249` invalide la mise en page au toucher.
- [ ] Première image d'un nouvel écran : 70 à 250 ms. Partiel : 44 à 205 ms, et l'animation ne saute plus son début.

## Mise en page et dessin

- [x] En-tête 18 points trop bas, grand titre 38 points trop bas ; barre d'onglets 34 points trop haute.
- [x] Feuille `.large` placée sous l'encoche (≈ 20 au lieu de ≈ 62) ; ≈ 40 points de vide sous son titre.
- [x] Texte : dernière ligne tronquée par « … » dans certaines piles, alors que la place existe.
- [x] `safeAreaBar` et barres : pas de fondu ni de flou du contenu qui passe dessous.
- [x] Ordre inversé des éléments de `topBarTrailing`.
- [x] Barres et `Form` : `accentColor` (bleu système) au lieu de `tint` ; flèche de retour bleue au lieu de noire (`NavigationNodes.swift:1074`).
- [x] Onglets : symboles au trait au lieu de pleins.
- [ ] Symboles différents ou absents (partiel : redessinés à la bonne taille, sans copier les tracés d'Apple) : `lock.fill`, `calendar.badge.clock`, `text.viewfinder`, `gift.fill`, `wifi.slash`, crayon.
- [x] `LabeledContent` dans un `Form` : valeur ni à droite ni grise ; fond du formulaire arrêté aux marges.
- [x] `navigationSubtitle` absent de la barre d'une feuille.
- [x] Mode sombre : fond de l'app arrêté aux marges, verre trop clair, `confirmationDialog` blanc avec texte blanc.

## Langue et accessibilité

- [x] `DatePicker` en anglais, « 50% » sans espace en français, axe de graphique en noms de jours complets.
- [x] « Close » non traduit ; noms des symboles lus ; page de fond encore exposée derrière une présentation.

## Reste à faire

Les trois cases vides ci-dessus, le rebond des pages courtes, et la position d'une feuille `.medium` ouverte sur une feuille `.large` (≈ 5 points trop haut).
