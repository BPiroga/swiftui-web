// The words the system itself puts on screen or in the accessibility tree (a back button, a
// search field's prompt), in the reader's language where it is known, English otherwise.

package enum _SystemStrings {
    private static func pick(_ locale: Locale, _ english: String, fr: String, es: String, de: String, pt: String, it: String) -> String {
        switch locale.identifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first.map(String.init) ?? "" {
        case "fr": fr
        case "es": es
        case "de": de
        case "pt": pt
        case "it": it
        default: english
        }
    }

    package static func back(_ l: Locale) -> String { pick(l, "Back", fr: "Retour", es: "Atrás", de: "Zurück", pt: "Voltar", it: "Indietro") }
    package static func close(_ l: Locale) -> String { pick(l, "Close", fr: "Fermer", es: "Cerrar", de: "Schließen", pt: "Fechar", it: "Chiudi") }
    package static func cancel(_ l: Locale) -> String { pick(l, "Cancel", fr: "Annuler", es: "Cancelar", de: "Abbrechen", pt: "Cancelar", it: "Annulla") }
    package static func search(_ l: Locale) -> String { pick(l, "Search", fr: "Rechercher", es: "Buscar", de: "Suchen", pt: "Buscar", it: "Cerca") }
    package static func clearText(_ l: Locale) -> String { pick(l, "Clear text", fr: "Effacer le texte", es: "Borrar texto", de: "Text löschen", pt: "Limpar texto", it: "Cancella testo") }
    package static func done(_ l: Locale) -> String { pick(l, "Done", fr: "OK", es: "OK", de: "Fertig", pt: "OK", it: "Fine") }
    package static func delete(_ l: Locale) -> String { pick(l, "Delete", fr: "Supprimer", es: "Eliminar", de: "Löschen", pt: "Apagar", it: "Elimina") }
    package static func edit(_ l: Locale) -> String { pick(l, "Edit", fr: "Modifier", es: "Editar", de: "Bearbeiten", pt: "Editar", it: "Modifica") }
    package static func grabber(_ l: Locale) -> String { pick(l, "Sheet Grabber", fr: "Poignée de la feuille", es: "Tirador de hoja", de: "Blattgriff", pt: "Alça da folha", it: "Maniglia del foglio") }
}
