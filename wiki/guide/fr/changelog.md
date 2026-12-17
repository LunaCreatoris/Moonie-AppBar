---
title: Journal des versions
description: Ce qui a changé dans AppBar, version par version, de la plus récente à la plus ancienne, et ce qu'il faut faire quand un changement te le demande.
order: 1
---

## Pas encore publié {#unreleased}

### Nouveautés {#unreleased-new}

- AppBar peut te prévenir quand une nouvelle version est publiée. À son premier lancement, il demande s'il peut
  vérifier ; si tu acceptes, il interroge GitHub une fois par jour, n'envoie que son numéro de version et ne
  télécharge jamais rien. Le menu du clic droit active ou coupe la vérification, et vérifie tout de suite avec
  **Check for updates now**.

## 0.5.1 - 2026-12-11 {#v0-5-1}

### Nouveautés {#v0-5-1-new}

- Première version à télécharger : `Moonie-AppBar-0.5.1.zip`, sur la page des versions du projet sur GitHub, contient
  l'app prête à l'emploi pour macOS 26 ou plus récent sur puce Apple. Rien ne change dans l'app elle-même.
- L'app n'est pas signée avec un identifiant de développeur Apple, donc macOS bloque sa première ouverture.
  Ouvre-la une fois, puis **Réglages Système > Confidentialité et sécurité > Ouvrir quand même**.
- La mise à jour est expliquée : quitte AppBar, remplace l'app, rouvre-la, puis retire Moonie-AppBar de
  **Réglages Système > Confidentialité et sécurité > Accessibilité** (le bouton moins) et autorise-la de nouveau.
  L'autorisation est propre à chaque build.

## 0.5.0 - 2026-11-26 {#v0-5-0}

### Changements incompatibles {#v0-5-0-breaking}

- L'app s'appelle désormais Moonie-AppBar : c'est `Moonie-AppBar.app`, et non plus `MoonieAppBar.app`. Fais pointer
  tout ce qui lance l'ancienne (un élément d'ouverture, un lanceur, un script) vers `Moonie-AppBar.app`, puis
  supprime `MoonieAppBar.app`. Tes choix et les apps retenues sont conservés. Si macOS le redemande, autorise de
  nouveau l'accessibilité.

### Nouveautés {#v0-5-0-new}

- AppBar a sa propre icône dans Applications et dans le Finder.
- AppBar est un logiciel libre, sous licence AGPL-3.0-or-later.

## 0.4.0 - 2026-11-26 {#v0-4-0}

### Nouveautés {#v0-4-0-new}

- **Add an app…** dans Manage : une app qu'AppBar ne peut pas lire (certaines apps ne répondent à aucune requête
  d'accessibilité) s'ajoute à la main. Tu choisis sa place dans Manage, un clic dans le tiroir ouvre l'app, et
  **Remove** l'oublie.

## 0.3.1 - 2026-11-26 {#v0-3-1}

### Corrections {#v0-3-1-fixed}

- Une app encore ouverte dont macOS retire l'icône une fois masquée apparaissait fermée dans Manage et manquait au
  tiroir. Elle reste désormais dans le tiroir, et un clic ouvre l'app elle-même.

## 0.3.0 - 2026-11-26 {#v0-3-0}

### Nouveautés {#v0-3-0-new}

- AppBar retient les apps qu'il a vues dans la barre des menus. Une app fermée qui était masquée reste dans le
  tiroir, atténuée : un clic l'ouvre. Manage affiche aussi les apps fermées, marquées **not running**, pour régler
  leur choix quand même.

## 0.2.1 - 2026-11-26 {#v0-2-1}

### Corrections {#v0-2-1-fixed}

- Dans le tiroir, une icône haute ne déborde plus sur le nom de son app.

## 0.2.0 - 2026-11-26 {#v0-2-0}

### Nouveautés {#v0-2-0-new}

- Manage propose trois choix pour chaque app : dans la barre, dans le tiroir, ou masquée partout. Entre le tiroir et
  masquée, le changement s'applique tout de suite ; pour la barre, AppBar ouvre le réglage de macOS et indique quelle
  app y activer ou désactiver.

## 0.1.1 - 2026-11-26 {#v0-1-1}

### Corrections {#v0-1-1-fixed}

- Sur macOS 26, le tiroir restait vide, comme si toutes les icônes étaient affichées. Les icônes masquées sont
  désormais trouvées.
- Une app qui ne répond pas ne bloque plus AppBar.
- L'app est mieux protégée contre du code glissé en elle pour profiter de son autorisation d'accessibilité.

## 0.1.0 - 2026-11-26 {#v0-1-0}

### Nouveautés {#v0-1-0-new}

- Première version. Une icône dans la barre des menus ouvre un tiroir avec les apps que tu as masquées de la barre
  des menus, chacune avec son icône et son nom ; un clic fait ce que ferait un clic sur son icône de la barre des
  menus.
- **Manage…** liste chaque app qui a une icône dans la barre des menus et sa place, et ouvre le réglage de macOS.
