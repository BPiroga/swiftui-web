# Profil iOS : écarts constatés avec un vrai iPhone

Relevé du 24 décembre 2026, sur une app SwiftUI complète (onglets, navigation, feuilles, plein écran, recherche, formulaire, graphique), comparée au simulateur iPhone 17 au format 402 × 874. Durées en millisecondes.

## Corrigé dans cette branche

- `LabelStyle` qui recompose un `Label` : récursion sans fin (`API/Label.swift`).
- `safeAreaInset` : récursion quand un champ prend le focus pendant la création de l'inset.
- `ShapeStyle` écrit par l'app : couleur appliquée aussi au texte.
- `fullScreenCover` : marges de l'écran respectées.
- Marges d'écran à encoche fixées par la page (`data-safe-top`, `data-safe-bottom`).
- Provisoire : sous-titre et grand titre arrondi, police arrondie de remplacement, dates en français.

## Bloquant

- [ ] **Aucun défilement dans une présentation.** `Runtime.scrollableNodes(at:)` (`Runtime/ScrollNodes.swift`) ne parcourt que `root.layoutChildren`, alors que `interactiveNode(at:)` consulte d'abord `presentationHit(at:)`. Dans une feuille rien ne bouge ; dans un `fullScreenCover`, c'est la page de fond qui défile.

## Animations et gestes

- [ ] Feuille : ouverture (≈ 470 sur iPhone) et fermeture (≈ 530 à 700) instantanées.
- [ ] Feuille : pas de geste pour redimensionner ou fermer, pas de poignée.
- [ ] `presentationDetents([.medium, .large])` s'ouvre en grand ; la liaison `selection` n'a pas d'effet ; pas d'interaction avec l'arrière-plan.
- [ ] `fullScreenCover` : ouverture (≈ 500) et fermeture (≈ 370) instantanées.
- [ ] `.transition(.push(from:))` : remplacement instantané (≈ 800).
- [ ] `ScrollView` : pas de rebond en haut ni en bas ; `refreshable` se relâche sans ressort.
- [ ] Élan trop court : distance parcourue bien inférieure pour le même geste.
- [ ] `NavigationStack` : pas de retour par le bord gauche ; barres superposées pendant le retour.
- [ ] Grand titre : reste à moitié effacé si le contenu est court, au lieu de se caler replié ou déplié.
- [ ] `searchable(placement: .navigationBarDrawer)` : champ placé en bas, sans animation, titre et boutons masqués.
- [ ] `confirmationDialog` : sans animation et mal placé par rapport au bouton.
- [ ] `TabView` : la capsule de sélection ne s'anime pas.
- [ ] L'effet de survol reste collé après un toucher ; anneau de focus visible sur écran tactile.

## Performance (version optimisée)

- [ ] Mise en page complète à chaque image animée : 10 à 13 ms, plus ≈ 10 ms de dessin, soit 35 à 45 images par seconde.
- [ ] `HoverNodes.swift:249` invalide la mise en page au toucher.
- [ ] Première image d'un nouvel écran : 70 à 250 ms.

## Mise en page et dessin

- [ ] En-tête 18 points trop bas, grand titre 38 points trop bas ; barre d'onglets 34 points trop haute.
- [ ] Feuille `.large` placée sous l'encoche (≈ 20 au lieu de ≈ 62) ; ≈ 40 points de vide sous son titre.
- [ ] Texte : dernière ligne tronquée par « … » dans certaines piles, alors que la place existe.
- [ ] `safeAreaBar` et barres : pas de fondu ni de flou du contenu qui passe dessous.
- [ ] Ordre inversé des éléments de `topBarTrailing`.
- [ ] Barres et `Form` : `accentColor` (bleu système) au lieu de `tint` ; flèche de retour bleue au lieu de noire (`NavigationNodes.swift:1074`).
- [ ] Onglets : symboles au trait au lieu de pleins.
- [ ] Symboles différents ou absents : `lock.fill`, `calendar.badge.clock`, `text.viewfinder`, `gift.fill`, `wifi.slash`, crayon.
- [ ] `LabeledContent` dans un `Form` : valeur ni à droite ni grise ; fond du formulaire arrêté aux marges.
- [ ] `navigationSubtitle` absent de la barre d'une feuille.
- [ ] Mode sombre : fond de l'app arrêté aux marges, verre trop clair, `confirmationDialog` blanc avec texte blanc.

## Langue et accessibilité

- [ ] `DatePicker` en anglais, « 50% » sans espace en français, axe de graphique en noms de jours complets.
- [ ] « Close » non traduit ; noms des symboles lus ; page de fond encore exposée derrière une présentation.

## Ordre conseillé

Défilement dans les présentations, feuilles, plein écran et `push`, rebond et élan, performance, marges et texte, couleurs et symboles.
