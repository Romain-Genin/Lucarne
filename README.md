<p align="center">
  <img src="docs/icon.png" width="128" alt="Icône de Lucarne">
</p>

<h1 align="center">Lucarne</h1>

<p align="center">Partage une zone 16:9 de ton écran ultra-large dans Google Meet, Zoom ou Teams.</p>

<p align="center">
  macOS 13+ · Swift · application de la barre des menus · aucune donnée collectée
</p>

Partager **une zone 16:9** de ton écran dans Google Meet (ou Zoom, Teams…) au lieu de l'écran entier. Pensé pour les écrans ultra-larges comme le Samsung Odyssey G9 : en partage plein écran, une image en 32:9 arrive minuscule chez les participants.

## Le principe

1. Lucarne délimite une zone 16:9 sur ton écran (par défaut au centre, sur toute la hauteur), entourée d'un cadre rouge que toi seul vois.
2. Pendant le partage, la zone est recopiée en direct (30 images/s, pointeur compris) dans une fenêtre nommée **« Lucarne – Zone partagée »**.
3. Dans Meet, tu présentes cette fenêtre **une seule fois**. Ensuite, tout ce que tu glisses dans la zone est vu par les participants, en pleine résolution. Ce qui est en dehors reste privé.

La fenêtre miroir est placée derrière toutes les autres, exactement sous la zone, et laisse passer les clics. Tu ne la vois donc pas, mais Meet la capture normalement.

## Installation

1. Télécharge `Lucarne-<version>.dmg` dans les [Releases](https://github.com/Romain-Genin/Lucarne/releases).
2. Ouvre-le et glisse **Lucarne** sur le dossier **Applications**.
3. Premier lancement : l'app n'étant pas notarisée par Apple, macOS la bloque une fois. Ouvre Réglages Système → Confidentialité et sécurité, puis clique sur « Ouvrir quand même » en bas de la page. Variante dans le Terminal : `xattr -dr com.apple.quarantine /Applications/Lucarne.app`.

## Compiler depuis les sources

Prérequis : macOS 13 ou plus récent, et les outils en ligne de commande (`xcode-select --install`).

```bash
cd Lucarne
./build.sh --install      # compile, copie dans /Applications et lance
```

Autres options : `./build.sh --universal` (Apple Silicon + Intel) et `./build.sh --dmg` (crée aussi le DMG à glisser-déposer ; `brew install create-dmg` pour la mise en page avec fond et flèche).

Lucarne vit dans la barre des menus (icône d'écran large) et n'a pas d'icône dans le Dock.

**Autorisations** (Réglages Système → Confidentialité et sécurité) :
- **Enregistrement de l'écran** : obligatoire pour recopier la zone. Après l'avoir activée, quitte et relance Lucarne.
- **Accessibilité** : facultative, seulement pour `⌃⌥⌘P` (placer la fenêtre active dans la zone).

L'app est signée « ad hoc » : chaque recompilation change sa signature, donc `--install` réinitialise ces autorisations et il faut les réactiver une fois.

## Utilisation avec Google Meet

| Étape | Comment |
|---|---|
| Démarrer / arrêter le partage de la zone | `⌃⌥⌘S` ou menu de Lucarne |
| Présenter dans Meet | Présenter maintenant → **Une fenêtre** → « Lucarne – Zone partagée » |
| Mettre une fenêtre dans la zone | la glisser, ou `⌃⌥⌘P` pour la caler exactement sur la zone |
| Déplacer ou redimensionner la zone | maintenir `⌥⌘` et glisser la zone, ses bords ou ses coins |

Pendant le partage, l'icône de Lucarne devient rouge.

Les raccourcis se changent dans Réglages et aide → Raccourcis.

### Avec Corral

Lucarne et Corral se partagent le clavier sans se gêner : Corral utilise `⌃⌥` + lettre ou flèche, Lucarne `⌃⌥⌘S` et `⌃⌥⌘P`. Chaque app publie ses raccourcis et lit ceux de l'autre : un raccourci déjà pris par Corral est refusé, et un avertissement apparaît si les deux apps utilisent les mêmes touches maintenues (réglages → Souris), avec un bouton pour corriger.

## Régler la zone

- **À la souris, n'importe quand** : maintiens `⌥⌘`, la zone apparaît avec des poignées. Glisse-la pour la déplacer, tire un bord ou un coin pour la redimensionner (16:9 conservé, `⇧` pour une forme libre). Relâche les touches pour terminer. Les touches se changent dans les réglages.
- **Menu → Position de la zone** : centre, gauche ou droite (16:9 sur toute la hauteur).
- **Menu → Ajuster la zone…** : un éditeur plein écran s'ouvre.
  - Cliquer-glisser hors de la zone pour en dessiner une nouvelle (16:9 imposé, `⇧` pour une forme libre).
  - Glisser la zone pour la déplacer, molette ou trackpad pour l'agrandir ou la réduire.
  - `C` pour la centrer, `F` pour revenir au 16:9 pleine hauteur.
  - `↩` ou double-clic pour valider, `Échap` pour annuler.

La zone peut changer pendant le partage : Meet suit en direct.

## Structure du code

```
Sources/Lucarne/
├── main.swift             point d'entrée (app sans Dock)
├── AppDelegate.swift      menu de la barre des menus, raccourcis, icône
├── ShareZone.swift        la zone : position, préréglages 16:9, sauvegarde
├── ShareController.swift  capture ScreenCaptureKit, fenêtre miroir, cadre rouge
├── ZoneEditor.swift       éditeur plein écran de la zone
├── ZoneHandles.swift      poignées de la zone (touches maintenues + souris)
├── Shortcuts.swift        raccourcis modifiables
├── Sibling.swift          coopération avec Corral (raccourcis, touches maintenues)
├── SettingsView.swift     fenêtre « Réglages et aide » (SwiftUI)
├── Overlay.swift          fenêtres de superposition, barre d'aide, boîtes de dialogue
├── Accessibility.swift    déplacement de la fenêtre active (⌃⌥⌘P)
├── HotKeys.swift          raccourcis globaux (Carbon)
└── Geometry.swift         conversions de coordonnées
```

L'icône est générée par `Tools/make_icon.py` (Python + Pillow).

## Limites connues

- La fenêtre partagée fait la taille de la zone : Meet la réduit ensuite à sa propre résolution d'envoi (souvent 1080p), ce qui reste net pour du texte.
- Si « Lucarne – Zone partagée » n'apparaît pas dans la liste de Meet, vérifie que le partage est bien démarré (icône rouge), puis rouvre la fenêtre de choix de Meet.
- macOS affiche son indicateur d'enregistrement d'écran pendant le partage : c'est normal.

## Publier une version

Le workflow `.github/workflows/release.yml` compile l'app sur un Mac de GitHub et joint le DMG à une release :

- `git tag v1.1.0 && git push origin v1.1.0` publie la release v1.1.0 (pense à mettre à jour `CFBundleShortVersionString` dans `Resources/Info.plist`) ;
- Actions → Release → *Run workflow* compile et joint le DMG au run ; en cochant **Publier**, la release est créée (version lue dans `Resources/Info.plist`), sans ligne de commande.

Chaque release contient aussi `Lucarne.dmg`, toujours accessible à la même adresse : `https://github.com/Romain-Genin/Lucarne/releases/latest/download/Lucarne.dmg`.

Avec un compte Apple Developer, ajoute les secrets décrits en tête du workflow : l'app est alors signée « Developer ID » et notarisée, macOS l'ouvre sans avertissement et garde les autorisations d'une version à l'autre.

## Confidentialité

Lucarne fonctionne entièrement sur ton Mac :

- la zone capturée est affichée uniquement dans la fenêtre locale « Lucarne – Zone partagée » : rien n'est enregistré sur le disque ni envoyé sur Internet par Lucarne ;
- c'est ton application de visio qui diffuse cette fenêtre, et seulement pendant que tu la présentes ;
- aucune donnée n'est collectée ni transmise, à qui que ce soit, auteur compris ; aucune connexion réseau, aucune télémétrie, aucun compte ;
- les réglages (position de la zone, options) restent dans les préférences macOS.

Autorisations utilisées : « Enregistrement de l'écran » pour recopier la zone, « Accessibilité » uniquement pour `⌃⌥⌘P`.

## Crédits

Développé par Romain Genin, avec l'aide de [Claude](https://claude.ai) (Anthropic).
