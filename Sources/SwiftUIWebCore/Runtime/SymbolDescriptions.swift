// The accessibility description of a system symbol (sw-toolbar-symbol-label, decision 0021):
// SwiftUI labels a control whose only content is `Image(systemName:)` with the symbol's
// localised description ("plus" reads as "Add"). The common ones as SF Symbols names them;
// any other symbol reads as its name with the dots and digits spelled out ("arrow.up.circle"
// → "Arrow Up Circle"), which is close to most descriptions.
package enum _SymbolDescriptions {
    package static func description(of name: String, locale: Locale) -> String {
        let base = name.hasSuffix(".fill") ? String(name.dropLast(5)) : name
        let language = locale.identifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first.map(String.init) ?? "en"
        if language == "fr" { return french[base] ?? french[name] ?? "Image" }
        if let known = table[base] ?? table[name] { return known }
        return name.split(separator: ".").map { part -> String in
            switch part {
            case "circle": return "Circle"
            case "square": return "Square"
            case "rectangle": return "Rectangle"
            case "slash": return "Slash"
            default: return part.prefix(1).uppercased() + part.dropFirst()
            }
        }.joined(separator: " ")
    }

    /// French, for the common ones; a name that is not there is not spelled out in English.
    private static let french: [String: String] = [
        "plus": "Ajouter", "minus": "Supprimer", "xmark": "Fermer", "checkmark": "Sélectionné", "trash": "Supprimer", "pencil": "Modifier",
        "square.and.pencil": "Écrire", "square.and.arrow.up": "Partager", "square.and.arrow.down": "Télécharger", "chevron.left": "Retour", "chevron.right": "Avancer", "chevron.up": "Vers le haut",
        "chevron.down": "Vers le bas", "chevron.backward": "Retour", "chevron.forward": "Avancer", "arrow.left": "Retour", "arrow.right": "Avancer", "arrow.up": "Vers le haut",
        "arrow.down": "Vers le bas", "arrow.clockwise": "Actualiser", "arrow.counterclockwise": "Recharger", "arrow.uturn.backward": "Annuler", "arrow.uturn.forward": "Rétablir", "arrow.backward": "Retour",
        "arrow.forward": "Avancer", "gear": "Réglages", "gearshape": "Réglages", "magnifyingglass": "Rechercher", "ellipsis": "Plus", "ellipsis.circle": "Plus",
        "info": "Infos", "info.circle": "Infos", "questionmark": "Point d’interrogation", "questionmark.circle": "Aide", "exclamationmark.triangle": "Attention", "play": "Lecture",
        "pause": "Pause", "stop": "Arrêt", "forward": "Avance rapide", "backward": "Retour rapide", "speaker.wave.2": "Haut-parleur", "speaker.slash": "Couper le son",
        "mic": "Micro", "mic.slash": "Micro coupé", "timer": "Minuteur", "clock": "Horloge", "calendar": "Calendrier", "star": "Étoile",
        "heart": "Cœur", "bell": "Cloche", "bell.slash": "Silence", "flag": "Drapeau", "tag": "Étiquette", "bookmark": "Signet",
        "pin": "Épingle", "house": "Domicile", "person": "Personne", "person.2": "Personnes", "person.3": "Groupe", "person.badge.plus": "Ajouter une personne",
        "person.crop.circle": "Profil", "list.bullet": "Liste", "line.3.horizontal": "Menu", "slider.horizontal.3": "Curseurs", "square.grid.2x2": "Grille", "sidebar.leading": "Barre latérale",
        "photo": "Photo", "camera": "Appareil photo", "video": "Vidéo", "map": "Plan", "location": "Position", "globe": "Globe",
        "link": "Lien", "paperclip": "Pièce jointe", "doc": "Document", "doc.text": "Document", "folder": "Dossier", "paperplane": "Envoyer",
        "envelope": "Mail", "phone": "Téléphone", "message": "Message", "text.bubble": "Commentaire", "lock": "Verrouillé", "lock.open": "Déverrouillé",
        "key": "Clé", "eye": "Afficher", "eye.slash": "Masquer", "cart": "Panier", "creditcard": "Carte bancaire", "bag": "Sac",
        "sparkles": "Étincelles", "lightbulb": "Ampoule", "sun.max": "Soleil", "moon": "Lune", "moon.zzz": "Repos", "cloud": "Nuage",
        "xmark.circle": "Effacer", "plus.circle": "Ajouter", "minus.circle": "Supprimer", "checkmark.circle": "Terminé", "checkmark.seal": "Validé", "arrow.up.circle": "Vers le haut",
        "arrow.down.circle": "Vers le bas", "hand.thumbsup": "Pouce levé", "hand.thumbsdown": "Pouce baissé", "arrow.up.arrow.down": "Trier", "line.3.horizontal.decrease.circle": "Filtrer", "arrow.triangle.2.circlepath": "Synchroniser",
        "wifi": "Wi-Fi", "wifi.slash": "Wi-Fi désactivé", "power": "Marche/arrêt", "printer": "Imprimer", "scissors": "Couper", "doc.on.doc": "Copier",
        "doc.on.clipboard": "Coller", "book": "Livre", "graduationcap": "Études", "briefcase": "Travail", "dumbbell": "Exercice", "gift": "Cadeau",
        "flame": "Flamme", "hourglass": "Sablier", "chart.bar": "Diagramme en barres", "chart.line.uptrend.xyaxis": "Courbe en hausse", "list.bullet.clipboard": "Presse-papiers", "calendar.badge.clock": "Calendrier",
        "clock.badge.exclamationmark": "Rappel", "rectangle.on.rectangle.angled": "Fiches", "text.viewfinder": "Texte dans un viseur", "widget.small.badge.plus": "Ajouter un widget", "pause.circle": "En pause", "circle": "Cercle",
    ]

    private static let table: [String: String] = [
        "plus": "Add", "minus": "Remove", "xmark": "Close", "checkmark": "Checkmark", "trash": "Delete", "pencil": "Edit",
        "square.and.pencil": "Compose", "square.and.arrow.up": "Share", "square.and.arrow.down": "Download",
        "chevron.left": "Back", "chevron.right": "Forward", "chevron.up": "Up", "chevron.down": "Down", "chevron.backward": "Back", "chevron.forward": "Forward",
        "arrow.left": "Back", "arrow.right": "Forward", "arrow.up": "Up", "arrow.down": "Down", "arrow.clockwise": "Refresh", "arrow.counterclockwise": "Reload",
        "arrow.uturn.backward": "Undo", "arrow.uturn.forward": "Redo", "arrow.backward": "Back", "arrow.forward": "Forward",
        "gear": "Settings", "gearshape": "Settings", "magnifyingglass": "Search", "ellipsis": "More", "ellipsis.circle": "More",
        "info": "Info", "info.circle": "Info", "questionmark": "Question Mark", "questionmark.circle": "Help", "exclamationmark.triangle": "Warning",
        "play": "Play", "pause": "Pause", "stop": "Stop", "forward": "Fast Forward", "backward": "Rewind", "forward.end": "Skip to End", "backward.end": "Skip to Beginning",
        "speaker.wave.2": "Speaker", "speaker.slash": "Mute", "mic": "Microphone", "mic.slash": "Microphone Off", "timer": "Timer", "clock": "Clock", "calendar": "Calendar",
        "star": "Star", "heart": "Heart", "bell": "Bell", "bell.slash": "Silence", "flag": "Flag", "tag": "Tag", "bookmark": "Bookmark", "pin": "Pin",
        "house": "Home", "person": "Person", "person.2": "People", "person.badge.plus": "Add Person", "person.crop.circle": "Profile", "person.3": "Group",
        "list.bullet": "List", "line.3.horizontal": "Menu", "slider.horizontal.3": "Sliders", "square.grid.2x2": "Grid", "sidebar.leading": "Sidebar",
        "photo": "Photo", "camera": "Camera", "video": "Video", "map": "Map", "location": "Location", "globe": "Globe", "link": "Link", "paperclip": "Attachment",
        "doc": "Document", "doc.text": "Document", "folder": "Folder", "paperplane": "Send", "envelope": "Mail", "phone": "Phone", "message": "Message", "text.bubble": "Comment",
        "lock": "Lock", "lock.open": "Unlock", "key": "Key", "eye": "Show", "eye.slash": "Hide", "cart": "Cart", "creditcard": "Credit Card", "bag": "Bag",
        "wand.and.stars": "Wand and Stars", "sparkles": "Sparkles", "lightbulb": "Lightbulb", "sun.max": "Sun", "moon": "Moon", "cloud": "Cloud",
        "xmark.circle": "Clear", "plus.circle": "Add", "minus.circle": "Remove", "checkmark.circle": "Done", "arrow.up.circle": "Up", "arrow.down.circle": "Down",
        "hand.thumbsup": "Thumbs Up", "hand.thumbsdown": "Thumbs Down", "trash.slash": "Restore", "crop": "Crop", "rotate.left": "Rotate Left", "rotate.right": "Rotate Right",
        "textformat": "Text Format", "bold": "Bold", "italic": "Italic", "underline": "Underline", "increase.indent": "Increase Indent", "decrease.indent": "Decrease Indent",
        "arrow.up.arrow.down": "Sort", "line.3.horizontal.decrease.circle": "Filter", "arrow.triangle.2.circlepath": "Sync", "icloud": "iCloud", "wifi": "Wi-Fi",
        "battery.100": "Battery", "power": "Power", "printer": "Print", "scissors": "Cut", "doc.on.doc": "Copy", "doc.on.clipboard": "Paste",
    ]
}
