import XCTest

/// Parcours complet dans le simulateur, avec une capture de chaque écran.
/// La photothèque du simulateur doit contenir une étiquette (voir .github/workflows/ios.yml).
final class ParcoursTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
    }

    private func capture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func reveal(_ e: XCUIElement) {
        for _ in 0..<8 where !e.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.isHittable, "introuvable : \(e)")
    }

    /// En cas d'échec, l'arbre des éléments à l'écran part dans le journal du test.
    override func record(_ issue: XCTIssue) {
        print("ÉCRAN AU MOMENT DE L'ÉCHEC\n\(app.debugDescription)")
        capture("echec")
        super.record(issue)
    }

    func testAjoutReglagesEtRelance() {
        app.buttons["Barre"].tap()
        XCTAssertTrue(app.staticTexts["1600 restantes"].exists, "calories restantes")
        capture("1-accueil")

        let name = app.textFields["Nom de l'aliment"]
        reveal(name)
        name.tap()
        name.typeText("Skyr")
        app.buttons["Suivant"].tap()
        app.textFields["Kcal"].typeText("63,5")
        app.buttons["OK"].tap()
        reveal(app.buttons["Ajouter"])
        app.buttons["Ajouter"].tap()
        reveal(app.staticTexts["Skyr"])
        capture("2-journal")

        app.buttons["Réglages"].tap()
        app.buttons["Prise de masse"].tap()
        XCTAssertTrue(app.buttons["Prise de masse"].isSelected)
        capture("3-reglages")
        app.buttons["Objectifs"].tap()
        capture("4-objectifs")
        app.buttons["Raccourcis"].tap()
        capture("5-raccourcis")
        app.buttons["Fermer"].tap()

        // Les données restent après une fermeture complète
        app.terminate()
        app.launch()
        reveal(app.staticTexts["Skyr"])
    }

    func testRenommerPuisSupprimerUnObjectif() {
        app.buttons["Muscle sport"].tap()
        XCTAssertTrue(app.buttons["Muscle sport"].isSelected)
        XCTAssertTrue(app.staticTexts["/ 2765 kcal"].exists, "objectif du nouveau type de jour")
        capture("14-huit-objectifs")
        app.buttons["Réglages"].tap()
        app.buttons["Objectifs"].tap()
        let edit = app.buttons["Modifier Muscle sport"]
        reveal(edit)
        edit.tap()
        XCTAssertTrue(app.buttons["Supprimer"].waitForExistence(timeout: 5))
        capture("15-crayon")
        app.buttons["Renommer"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(" A")
        capture("16-renommer")
        app.alerts.buttons["Enregistrer"].tap()
        let renamed = app.buttons["Modifier Muscle sport A"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        app.buttons["Fermer"].tap()
        XCTAssertTrue(app.buttons["Muscle sport A"].waitForExistence(timeout: 5))
        capture("17-renomme")

        app.buttons["Réglages"].tap()
        app.buttons["Objectifs"].tap()
        reveal(renamed)
        renamed.tap()
        app.buttons["Supprimer"].tap()
        XCTAssertTrue(app.staticTexts["Supprimer l'objectif « Muscle sport A » ?"].waitForExistence(timeout: 5))
        capture("18-supprimer")
        app.buttons["Supprimer"].firstMatch.tap()
        XCTAssertTrue(renamed.waitForNonExistence(timeout: 5))
        app.buttons["Fermer"].tap()
        XCTAssertTrue(app.buttons["Sèche sport"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Muscle sport A"].exists)
        XCTAssertTrue(app.buttons["Sèche sport"].isSelected)
        capture("19-supprime")
    }

    func testEtiquetteDepuisLaPhototheque() {
        let button = app.buttons["Photo de l'étiquette"].firstMatch
        reveal(button)
        button.tap()
        // Quand le simulateur a un appareil photo (iOS 27), l'app demande d'abord d'où vient la photo
        let library = app.buttons["Choisir une photo"]
        if library.waitForExistence(timeout: 5) { library.tap() }
        // La photothèque s'affiche dans un autre processus
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        capture("6-phototheque")
        // La feuille glisse encore quand la photo apparaît
        let ready = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: photo)
        _ = XCTWaiter().wait(for: [ready], timeout: 15)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Étiquette lue'")).firstMatch.waitForExistence(timeout: 90))
        capture("7-etiquette")
        // L'étiquette donne 13,5 g pour 100 g et une portion de 40 g : l'app remplit pour une portion
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Pour 100 g : 371 kcal · 13,5 g P'")).firstMatch.exists, "valeurs pour 100 g")
        XCTAssertEqual(app.textFields["Prot. (g)"].value as? String, "5,4")
    }

    func testPoidsSansPesee() {
        app.buttons["7 jours"].tap()
        XCTAssertTrue(app.staticTexts["Aucune pesée trouvée dans Santé sur les 30 derniers jours."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dernière pesée'")).firstMatch.exists)
        capture("13-poids")
    }

    func testPasDemandentPoidsEtTaille() {
        let button = app.buttons["Activer les pas"]
        reveal(button)
        button.tap()
        let weight = app.textFields["Poids (kg)"]
        XCTAssertTrue(weight.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Enregistrer"].isEnabled)
        weight.tap()
        weight.typeText("70")
        app.textFields["Taille (cm)"].tap()
        app.textFields["Taille (cm)"].typeText("175")
        capture("8-mesures")
        app.buttons["Enregistrer"].tap()
        // Le simulateur ne compte pas les pas : l'app doit le dire au lieu de rester bloquée
        XCTAssertTrue(app.staticTexts["Cet appareil ne compte pas les pas."].waitForExistence(timeout: 15))
        capture("9-pas")

        // Dépense de base : l'app demande ce qui manque
        let complete = app.buttons["Compléter mes mesures"]
        reveal(complete)
        capture("10-depense-a-completer")
        complete.tap()
        let sex = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sexe'")).firstMatch
        XCTAssertTrue(sex.waitForExistence(timeout: 5))
        reveal(sex)
        sex.tap()
        app.buttons["Femme"].tap()
        let year = app.textFields["Année de naissance"]
        reveal(year)
        year.tap()
        year.typeText("1980")
        capture("11-mesures-completes")
        app.buttons["Enregistrer"].tap()
        // Sans aucun pas connu, pas de chiffre inventé
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aucun pas trouvé'")).firstMatch.waitForExistence(timeout: 15))
        capture("12-depense")
    }
}
