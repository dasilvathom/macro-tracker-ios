# Macros, l'app iPhone

Elle reprend l'[appli web](https://github.com/dasilvathom/macro-tracker) : journal du jour, raccourcis, objectifs par type de jour, moyennes sur 7 jours. Elle lit en plus les étiquettes avec l'outil de reconnaissance de texte d'Apple et compte les pas du jour. Tout reste sur l'iPhone.

## Installer l'app

Il faut un Mac avec Xcode 16 ou plus récent, et un iPhone sous iOS 16 ou plus récent. Un identifiant Apple gratuit suffit.

1. Récupère le dépôt sur le Mac, par exemple avec GitHub Desktop.
2. Ouvre `MacroTracker.xcodeproj` dans Xcode.
3. Dans **Xcode > Settings > Accounts** (dans certaines versions **Apple Accounts**), ajoute ton identifiant Apple.
4. À gauche, clique sur **MacroTracker** tout en haut, puis sur la cible **MacroTracker**, onglet **Signing & Capabilities**. Dans **Team**, choisis ton nom suivi de « (Personal Team) ».
5. Branche l'iPhone au Mac. Sur l'iPhone, accepte de faire confiance à l'ordinateur.
6. En haut de la fenêtre, choisis **Macros avec Santé**, puis ton iPhone.
7. Clique sur ▶.

Au premier lancement, l'iPhone demande deux réglages :

- **Mode développeur** : Réglages > Confidentialité et sécurité > Mode développeur. L'iPhone redémarre.
- **Confiance** : Réglages > Général > VPN et gestion de l'appareil, touche ton identifiant Apple, puis « Faire confiance ».

### Si Xcode refuse Santé

Avec un compte gratuit, Xcode peut afficher une erreur qui parle de **HealthKit**. Choisis alors **Macros sans Santé** en haut de la fenêtre et relance ▶. L'app est la même, mais elle lit les pas avec le podomètre de l'iPhone. Les pas d'une Apple Watch ne sont pas comptés dans ce cas.

### Tous les 7 jours avec un compte gratuit

Apple fait expirer l'app au bout de 7 jours. Rebranche l'iPhone et clique sur ▶ : elle repart, et tes données sont conservées tant que tu ne supprimes pas l'app. Un compte développeur payant évite cette étape.

## Calories des pas

Le poids et la taille viennent de Santé, sauf si tu les corriges dans l'app. Sans Santé, l'app te les demande.

- distance = pas × taille × 0,414
- calories = distance en km × poids en kg × 0,5

C'est une estimation de la marche à plat, en plus de la dépense au repos. Elle ne compte ni la course, ni les côtes, et elle ne change pas les objectifs du jour.

## Calories des séances Hevy

L'app lit chez Hevy tes séances du jour et celles des 30 derniers jours (les 7 derniers comptent dans les dépenses de « 7 jours », les 30 dans la dépense de base), avec une clé API. Il faut un compte Hevy Pro : crée la clé sur https://hevy.com/settings?developer, puis colle-la dans l'app, dans Réglages > Général > Séances Hevy. La clé reste dans le trousseau de l'iPhone. Ne l'écris jamais dans le code : ce dépôt est public.

- calories = 2,5 × poids en kg × durée en heures (musculation à 3,5 MET, moins le repos)
- les pas faits pendant la séance ne sont pas comptés une deuxième fois dans la marche

## Dépense de base (TDEE)

C'est la dépense totale d'une journée habituelle. L'app te demande ton sexe et ton année de naissance, qui restent sur l'iPhone.

- métabolisme de base (Mifflin-St Jeor) = 10 × poids en kg + 6,25 × taille en cm - 5 × âge, puis + 5 pour un homme ou - 161 pour une femme
- niveau d'activité = 1,4 (travail assis) + calories moyennes par jour des pas et des séances sur 30 jours / métabolisme de base
- dépense de base = métabolisme de base × niveau d'activité

C'est un repère affiché à part : les pas et la séance du jour ne s'y ajoutent pas, et il ne change ni les objectifs ni les moyennes. Sans Santé, l'iPhone ne garde que 7 jours de pas.

## Pour modifier le code

- `MacroTracker/Core` : calculs, historique et lecture d'étiquette. Se teste avec `swift test`.
- `MacroTracker/App` : écrans, enregistrement, pas.
- `UITests` : parcours dans le simulateur, lancé sur GitHub à chaque pull request.
- À chaque version installée, mettre à jour la date de `MacroTracker/App/AppInfo.swift`. Le numéro de version ne change que sur demande.
