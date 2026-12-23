import Foundation
import NaturalLanguage

// MARK: - Que el dictado no salga en otro idioma
//
// Voxtral Realtime no admite fijar el idioma (solo autodetecta) y a veces
// interpreta voz en español como alemán, inglés o hindi; Fish Audio recibe
// `language=es` y aun así ha devuelto chino. Aquí se detecta ese texto y se
// repite el dictado con un motor local que sí tiene el español fijado.
enum GuardiaIdioma {

    /// Fragmento más largo que NO está en español, o nil si todo lo está.
    /// Se mira por frases: el motor puede desviarse solo al empezar y volver
    /// al español después, y en el total ganaría el español.
    static func fragmentoAjeno(_ texto: String) -> String? {
        let letras = texto.unicodeScalars.filter { $0.properties.isAlphabetic }
        // Por encima de U+024F ya no hay letras latinas.
        let ajenas = letras.filter { $0.value > 0x24F }.count
        if ajenas > 0, Double(ajenas) / Double(letras.count) > 0.15 { return texto }

        return texto.components(separatedBy: CharacterSet(charactersIn: ".!?¡¿…\n"))
            .filter { esAjena($0) }
            .max { $0.count < $1.count }?
            .trimmingCharacters(in: .whitespaces)
    }

    /// Repite el dictado con un motor local que tenga el español fijado y
    /// devuelve su texto y su nombre. Devuelve nil si no hace falta, si no hay
    /// motor o si el resultado no es fiable: en ese caso vale el original.
    static func corregir(_ texto: String, proveedor: String, wav: CuerpoMultipart.Origen,
                         alRepetir: () -> Void = {},
                         completion: @escaping ((texto: String, motor: String)?) -> Void) {
        // ElevenLabs respeta el idioma fijado: 0 desvíos en 5 226 dictados.
        guard Config.dictadoSoloEspanol(), !proveedor.hasPrefix("ElevenLabs"),
              fragmentoAjeno(texto) != nil else { completion(nil); return }
        guard let motor = RedSeguridadDictado.motorLotes(),
              !motor.modelo.lowercased().contains("realtime") else {
            Log.log(.ia, "dictado: \(proveedor) devolvió otro idioma y no hay motor local con el español fijado")
            completion(nil); return
        }
        Log.log(.ia, "dictado: \(proveedor) devolvió otro idioma — lo repito en español con \(motor.nombre)")
        alRepetir()
        TranscribeCpp.run(wav: wav, modelo: motor.modelo) { r in
            switch r {
            case .failure(let e):
                Log.log(.ia, "dictado: \(motor.nombre) no pudo repetirlo (\(e.localizedDescription)) — entrego el original")
                completion(nil)
            case .success(let nuevo):
                // Un resultado mucho más corto perdería parte de lo dictado.
                guard RedSeguridadDictado.palabras(nuevo) * 2 >= RedSeguridadDictado.palabras(texto) else {
                    Log.log(.ia, "dictado: \(motor.nombre) devolvió menos de la mitad — entrego el original")
                    completion(nil); return
                }
                completion((nuevo, motor.nombre))
            }
        }
    }

    private static func esAjena(_ frase: String) -> Bool {
        // Con menos palabras el reconocedor confunde nombres propios y
        // términos técnicos en inglés con un cambio de idioma.
        guard frase.split(separator: " ").count >= 6 else { return false }
        let r = NLLanguageRecognizer()
        r.processString(frase)
        let h = r.languageHypotheses(withMaximum: 5)
        guard let (idioma, confianza) = h.max(by: { $0.value < $1.value }) else { return false }
        return idioma != .spanish && confianza >= 0.8 && (h[.spanish] ?? 0) < 0.1
    }
}
