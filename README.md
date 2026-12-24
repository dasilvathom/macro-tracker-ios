# Kalo, l'app iPhone

Elle reprend l'[appli web](https://github.com/dasilvathom/macro-tracker) : journal du jour, raccourcis, objectifs par type de jour, moyennes sur 7 jours. Elle lit en plus les étiquettes avec la reconnaissance de texte d'Apple, puis Apple Intelligence si la lecture n'est pas sûre (iOS 27), et compte les pas du jour. Tout reste sur l'iPhone.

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

- musculation = poids en kg × (1 × heures hors cardio + coût des séries) + 1 kcal par tonne soulevée, avec un plafond de 5 × poids × heures
- coût d'une série, selon les muscles que Hevy indique pour l'exercice : 0,136 pour un grand mouvement des jambes ou du corps entier (squat, soulevé de terre, presse), 0,068 pour un développé ou un tirage, 0,045 pour un exercice d'isolation, 0,036 pour les abdominaux. À durée égale, plus de séries donnent donc plus de calories
- tapis, course et marche = distance en km × poids × 0,5, ou × 1 au-dessus de 7,2 km/h (la pente n'est pas connue)
- autre cardio (vélo, rameur, elliptique…) = (MET - 1) × poids × durée, et cette durée est retirée de celle de la musculation
- sans aucun détail dans la séance : 2,5 × poids × heures
- les MET viennent du [Compendium of Physical Activities 2024](https://pacompendium.com/conditioning-exercise/), sauf celui de l'isolation. Le rythme habituel de 22 séries par heure et le coût des repos sont des hypothèses : le total reste une estimation
- les pas faits pendant la séance ne sont pas comptés une deuxième fois dans la marche

## Dépense calorique (TDEE)

C'est la dépense totale d'une journée habituelle. L'app te demande ton sexe et ton année de naissance, qui restent sur l'iPhone.

- métabolisme de base (Mifflin-St Jeor) = 10 × poids en kg + 6,25 × taille en cm - 5 × âge, puis + 5 pour un homme ou - 161 pour une femme
- niveau d'activité = 1,4 (travail assis) + calories moyennes par jour des pas et des séances sur 30 jours / métabolisme de base
- dépense de base = métabolisme de base × niveau d'activité

Vérifié le 23/12/2026 avec des sources publiées :

- Mifflin-St Jeor est l'équation la plus fiable parmi celles comparées, mais elle se trompe de plus de 10 % pour [environ une personne sur cinq](https://pubmed.ncbi.nlm.nih.gov/12963943/)
- la [FAO](https://www.fao.org/4/Y5686e/y5686e07.htm) (tableau 5.1) donne 1,53 pour un employé de bureau qui marche une heure par jour. En remplaçant la marche, le ménage et la cuisine par du temps assis, il reste 1,38 : le 1,4 ne compte donc presque pas de pas, et il n'y a pas de seuil de pas à retirer
- une [étude sur 11 hommes](https://www.ncbi.nlm.nih.gov/pmc/articles/PMC3245484/) donne 1,42 pour 9 000 pas en chambre fermée et 1,73 pour 10 000 pas dans la vie courante. L'app donne environ 1,55, entre les deux

La carte montre aussi la dépense d'aujourd'hui : métabolisme de base × 1,4 pour la journée entière, plus les pas et la séance du jour. Elle monte au fil de la journée (pas relus chaque minute quand l'app est ouverte, séances à chaque retour dans l'app).

Le déficit ou le surplus du jour = calories des aliments notés - dépense d'aujourd'hui. « 7 jours » fait le même calcul pour chaque jour passé (métabolisme de base × 1,4 + pas et séances de ce jour), sauf les jours sans aliment noté ou sans pas connus.

Dans Réglages > Général, « Période en cours » choisit les couleurs du déficit et du surplus : déficit en vert en sèche, surplus en vert en prise de masse. Ce choix ne change ni les objectifs ni les types de jour.

## Objectifs

Chaque type de jour a ses objectifs (huit au départ). Dans Réglages > Objectifs, le crayon permet de le renommer ou de le supprimer, sauf le dernier ; dans Réglages > Général, « Objectifs affichés » choisit ceux de l'écran principal.

Ce sont des repères affichés à part : la moyenne des 30 jours n'entre pas dans le chiffre du jour, et ils ne changent ni les objectifs ni les moyennes. Sans Santé, l'iPhone ne garde que 7 jours de pas.

## Poids

« 7 jours » affiche en premier les pesées de Santé sur les 7 et les 30 derniers jours, aujourd'hui compris. Chaque jour pesé compte autant, même avec plusieurs pesées. Ces chiffres ne servent pas aux calculs de calories. La carte indique la date de la dernière pesée. Santé est relue à chaque ouverture de l'écran et à chaque retour dans l'app.

- moyenne : un tiret signifie qu'il n'y a aucune pesée
- kilos pris ou perdus : écart entre le premier et le dernier jour pesé, sur la droite qui passe au plus près de toutes les pesées (régression linéaire). Il faut au moins 3 jours pesés, qui couvrent au moins la moitié de la période
- tendance : stable en dessous de 0,3 kg, sinon hausse ou baisse

## Pour modifier le code

- `MacroTracker/Core` : calculs, historique et lecture d'étiquette. Se teste avec `swift test`.
- `MacroTracker/App` : écrans, enregistrement, pas.
- `UITests` : parcours dans le simulateur, lancé sur GitHub à chaque pull request.
- À chaque version installée, mettre à jour la date de `MacroTracker/App/AppInfo.swift`. Le numéro de version ne change que sur demande.
