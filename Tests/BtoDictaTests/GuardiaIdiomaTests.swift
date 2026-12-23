import XCTest
@testable import BtoDicta

final class GuardiaIdiomaTests: XCTestCase {
    func testDetectaOtroIdioma() {
        for t in ["Hier ist das Dokument und wir müssen die Termine der Woche prüfen.",
                  "They built it for all the offices and the equipment in each place.",
                  "यह दस्तावेज़ कल तक तैयार हो जाना चाहिए",
                  "嗯。",
                  // Solo se desvía al empezar: en el total gana el español.
                  "They built it for all the offices and the equipment in each place. Eso, por favor, para que también lo revises hoy mismo con todo el equipo y me avises cuando esté listo para enviarlo."] {
            XCTAssertNotNil(GuardiaIdioma.fragmentoAjeno(t), t)
        }
    }

    func testNoTocaElEspanolConTerminosTecnicos() {
        for t in ["Haz el commit, luego el push y después el deploy en el servidor.",
                  "Revisa el backend, el frontend y el pipeline de la aplicación por favor.",
                  "Sí, gracias.", "OK", "", "Mañana revisamos el informe con todo el equipo."] {
            XCTAssertNil(GuardiaIdioma.fragmentoAjeno(t), t)
        }
    }

    /// Recorrido real con Whisper local. Necesita un WAV dictado en español
    /// y una carpeta aislada con `models/` y `providers.json`:
    /// BTODICTA_DIR=/ruta BTODICTA_WAV_IDIOMA=/ruta/audio.wav swift test --filter GuardiaIdioma
    func testRepiteEnEspanolConAudioReal() throws {
        let entorno = ProcessInfo.processInfo.environment
        guard entorno["BTODICTA_DIR"] != nil, let ruta = entorno["BTODICTA_WAV_IDIOMA"] else {
            throw XCTSkip("sin audio de prueba")
        }
        let wav = CuerpoMultipart.Origen.archivo(URL(fileURLWithPath: ruta))
        let ajeno = "Hier ist das Dokument und wir müssen die Termine der Woche prüfen."
        let fin = expectation(description: "repetido")
        GuardiaIdioma.corregir(ajeno, proveedor: "Voxtral (en vivo)", wav: wav) { r in
            XCTAssertNotNil(r)
            XCTAssertNil(GuardiaIdioma.fragmentoAjeno(r?.texto ?? ajeno))
            print("RESULTADO:", r?.motor ?? "-", r?.texto ?? "-")
            fin.fulfill()
        }
        wait(for: [fin], timeout: 60)
        XCTAssertTrue(FileManager.default.fileExists(atPath: ruta), "el audio original no se toca")
    }
}
