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

    private func openAdd() {
        app.buttons["Ajouter un aliment"].tap()
        XCTAssertTrue(app.buttons["Photo de l'étiquette"].waitForExistence(timeout: 5))
    }

    private func gauge(_ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND value != nil", label)).firstMatch
    }

    func testAjoutReglagesEtRelance() {
        openAdd()
        capture("1-ajouter")
        app.buttons["Barre"].tap()
        let calories = gauge("Calories")
        XCTAssertTrue(calories.waitForExistence(timeout: 5))
        let left = expectation(for: NSPredicate(format: "value BEGINSWITH '1' AND value CONTAINS '600 restantes'"), evaluatedWith: calories)
        wait(for: [left], timeout: 5)
        capture("2-accueil")

        openAdd()
        let name = app.textFields["Nom de l'aliment"]
        reveal(name)
        name.tap()
        name.typeText("Skyr")
        app.buttons["Suivant"].tap()
        app.textFields["Calories"].typeText("63,5")
        app.buttons["OK"].tap()
        reveal(app.buttons["Ajouter"])
        app.buttons["Ajouter"].tap()
        reveal(app.staticTexts["Skyr"])
        capture("3-journal")

        app.buttons["Réglages"].tap()
        app.buttons["Prise de masse"].tap()
        XCTAssertTrue(app.buttons["Prise de masse"].isSelected)
        capture("4-reglages")
        app.buttons["Objectifs"].tap()
        XCTAssertTrue(app.navigationBars["Objectifs"].waitForExistence(timeout: 5))
        capture("5-objectifs")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.buttons["Raccourcis"].waitForExistence(timeout: 5))
        app.buttons["Raccourcis"].tap()
        XCTAssertTrue(app.navigationBars["Raccourcis"].waitForExistence(timeout: 5))
        app.buttons["Modifier Gaufre"].tap()
        XCTAssertTrue(app.textFields["Nom du raccourci"].waitForExistence(timeout: 5))
        capture("6-raccourcis")

        // Les données restent après une fermeture complète
        app.terminate()
        app.launch()
        reveal(app.staticTexts["Skyr"])
    }

    func testRenommerPuisSupprimerUnObjectif() {
        let picker = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Type de jour'")).firstMatch
        picker.tap()
        app.buttons["Muscle sport"].tap()
        XCTAssertTrue(app.buttons["Type de jour : Muscle sport"].waitForExistence(timeout: 5))
        XCTAssertTrue((gauge("Calories").value as? String ?? "").contains("765"), "objectif du nouveau type de jour")
        capture("14-type-de-jour")
        app.buttons["Réglages"].tap()
        app.buttons["Objectifs"].tap()
        // La carte du type de jour choisi est déjà ouverte
        let rename = app.buttons["Renommer"]
        XCTAssertTrue(rename.waitForExistence(timeout: 5))
        reveal(rename)
        rename.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.typeText(" A")
        capture("16-renommer")
        app.alerts.buttons["Enregistrer"].tap()
        let renamed = app.buttons["Modifier Muscle sport A"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        capture("17-renomme")

        reveal(app.buttons["Supprimer"].firstMatch)
        app.buttons["Supprimer"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Supprimer l'objectif « Muscle sport A » ?"].waitForExistence(timeout: 5))
        capture("18-supprimer")
        // Le bouton de la confirmation est au-dessus de celui de la carte
        let buttons = app.buttons.matching(identifier: "Supprimer")
        buttons.element(boundBy: buttons.count - 1).tap()
        XCTAssertTrue(renamed.waitForNonExistence(timeout: 5))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Aujourd'hui"].tap()
        XCTAssertTrue(app.buttons["Type de jour : Sèche sport"].waitForExistence(timeout: 5))
        capture("19-supprime")
    }

    func testEtiquetteDepuisLaPhototheque() {
        openAdd()
        app.buttons["Photo de l'étiquette"].tap()
        // Quand le simulateur a un appareil photo (iOS 27), l'app demande d'abord d'où vient la photo
        let library = app.buttons["Choisir une photo"]
        if library.waitForExistence(timeout: 5) { library.tap() }
        // La photothèque s'affiche dans un autre processus
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 30))
        capture("7-phototheque")
        // La feuille glisse encore quand la photo apparaît
        let ready = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: photo)
        _ = XCTWaiter().wait(for: [ready], timeout: 15)
        photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["Étiquette lue"].waitForExistence(timeout: 90))
        capture("8-etiquette")
        // L'étiquette donne 13,5 g pour 100 g et une portion de 40 g : l'app remplit pour une portion
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Pour 100 g : 371 kcal · 13,5 g P'")).firstMatch.exists, "valeurs pour 100 g")
        // La feuille « Ajouter », dessous, a aussi un champ « Protéines » : on lit celui de l'étiquette
        let proteins = app.textFields.matching(NSPredicate(format: "label == 'Protéines'")).allElementsBoundByIndex.first { $0.isHittable }
        XCTAssertEqual(proteins?.value as? String, "5,4")
        app.buttons["Plus"].tap()
        XCTAssertNotEqual(proteins?.value as? String, "5,4", "la quantité change les valeurs")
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
        app.buttons["OK"].tap()
        capture("9-mesures")
        reveal(app.buttons["Enregistrer"])
        app.buttons["Enregistrer"].tap()
        // Le simulateur ne compte pas les pas : l'app doit le dire au lieu de rester bloquée
        XCTAssertTrue(app.staticTexts["Cet appareil ne compte pas les pas."].waitForExistence(timeout: 15))

        // Dépense : l'app demande ce qui manque
        let complete = app.buttons["Compléter mes mesures"]
        reveal(complete)
        capture("10-depense-a-completer")
        complete.tap()
        XCTAssertTrue(app.buttons["Femme"].waitForExistence(timeout: 5))
        app.buttons["Femme"].tap()
        let year = app.textFields["Année de naissance"]
        reveal(year)
        year.tap()
        year.typeText("1980")
        app.buttons["OK"].tap()
        XCTAssertTrue(app.staticTexts["Ta dépense de base, sans pas ni séance"].exists || app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Ta dépense de base'")).firstMatch.exists)
        capture("11-mesures-completes")
        reveal(app.buttons["Enregistrer"])
        app.buttons["Enregistrer"].tap()
        // Sans aucun pas connu, pas de chiffre inventé
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Aucun pas trouvé'")).firstMatch.waitForExistence(timeout: 15))
        capture("12-depense")
    }
}
