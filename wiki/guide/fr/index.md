---
title: Moonie-AppBar
description: AppBar garde à un clic les apps que tu masques de la barre des menus.
status: Version 0.5.1
github: https://github.com/LunaCreatoris/Moonie-AppBar
order: 10
---

## Ce que fait AppBar {#what-appbar-does}

AppBar pose une seule icône dans la barre des menus. Un clic dessus ouvre un tiroir qui contient les apps que tu as
masquées de la barre des menus, avec leur icône et leur nom. Un clic sur une app du tiroir fait ce que ferait un clic
sur son icône de la barre des menus : son menu s'ouvre, ou l'app s'ouvre.

Les icônes se masquent avec macOS lui-même : **Réglages Système > Barre des menus > Autoriser dans la barre des
menus**. AppBar ne déplace et ne recouvre rien dans la barre des menus, ne fait aucune capture d'écran et n'utilise
aucune interface privée. Les icônes cachées derrière l'encoche d'un écran de portable se retrouvent de la même façon :
masque-les, elles sont dans le tiroir.

## Pour commencer {#getting-started}

1. Installe-le depuis le zip de la
   [dernière version](https://github.com/LunaCreatoris/Moonie-AppBar/releases/latest) : déplace `Moonie-AppBar.app`
   dans `/Applications`. Il n'est pas signé avec un identifiant de développeur Apple, donc macOS bloque sa première
   ouverture : ouvre-le une fois, puis **Réglages Système > Confidentialité et sécurité > Ouvrir quand même**. Ou
   construis-le et lance-le depuis le dépôt : `just run`.
2. Autorise-le une fois dans **Réglages Système > Confidentialité et sécurité > Accessibilité**. Cette autorisation
   lui permet de lister les icônes de la barre des menus et de cliquer dessus à ta place.
3. Masque les icônes que tu ne veux pas voir, dans **Réglages Système > Barre des menus**.
4. Clique sur l'icône d'AppBar : les apps masquées sont dans le tiroir.

## Gérer la liste {#managing}

Clic droit sur l'icône d'AppBar, puis **Manage…** : toutes les apps qui ont une icône dans la barre des menus, chacune
avec trois choix.

| Choix | Ce qui se passe |
|---|---|
| **In the bar** | Son icône est visible dans la barre des menus. |
| **In the drawer** | Masquée de la barre des menus, à un clic dans le tiroir. |
| **Hidden** | Masquée de la barre des menus et absente du tiroir. |

Entre le tiroir et masqué, le changement appartient à AppBar et s'applique tout de suite. Dans la barre ou non, c'est
l'interrupteur de macOS : AppBar ouvre **Réglages Système > Barre des menus** et indique quelle app y activer ou
désactiver, puis tu appuies sur **Refresh**. `just list` affiche la même liste dans un terminal.

## Mises à jour {#updates}

À son premier lancement, AppBar demande s'il peut vérifier les mises à jour. Avec **Check automatically**, il interroge
GitHub, à chaque lancement puis une fois par jour, si une version plus récente est publiée. Il n'envoie que son
numéro de version, et ne télécharge ni n'installe jamais rien. Avec **Do not check**, ou si tu fermes la question
sans répondre, il ne se connecte à rien.

Quand une version plus récente est publiée, **Version X.Y.Z is available** s'affiche en haut du tiroir et du menu du
clic droit : un clic ouvre la page de cette version. Pour mettre à jour, suis les étapes indiquées sur cette page.

Le choix se change dans le menu du clic droit : **Check for updates automatically** active ou désactive la
vérification, et **Check for updates now** vérifie tout de suite et affiche le résultat.

## Bon à savoir {#good-to-know}

- AppBar retient les apps qu'il a déjà vues. Une app fermée qui était masquée de la barre reste dans le tiroir,
  atténuée : un clic l'ouvre. Manage l'affiche aussi, marquée **not running**, pour régler son choix même fermée.
- Pour certaines apps, macOS retire complètement l'icône une fois masquée. AppBar les connaît quand même : elles
  restent dans le tiroir, et un clic ouvre l'app elle-même (son icône n'est plus cliquable).
- Une app qu'AppBar ne peut pas lire du tout (certaines apps ne répondent à aucune requête d'accessibilité)
  s'ajoute à la main : **Add an app…** dans Manage. Son choix est alors celui que tu fais là, un clic dans le tiroir
  ouvre l'app, et **Remove** l'oublie.

- Le tiroir montre l'icône propre à chaque app, pas son icône en direct de la barre des menus (un badge ou un état qui
  change n'y apparaît pas).
- macOS 26 ou plus récent.
- Les éléments d'Apple (Wi-Fi, son, batterie, horloge…) gardent leurs propres réglages et ne vont pas dans le tiroir.
- Ce qui a changé à chaque version, et ce qu'il faut faire en mettant à jour : [Journal des versions](changelog.md).
