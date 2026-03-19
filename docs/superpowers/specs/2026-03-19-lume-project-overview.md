# Lume — Vue d'ensemble du projet

## Qu'est-ce que Lume

Émulateur de terminal macOS natif en Swift. Philosophie : reprendre les bonnes idées de Warp (blocks, éditeur de texte moderne, UX soignée) sans la lourdeur (inscription, télémétrie, IA intégrée envahissante).

Principes :
- 100% offline, zéro compte, zéro télémétrie
- Ultra léger (< 50 MB, démarrage < 500ms)
- Open source
- Pensé comme le meilleur compagnon pour Claude Code

Stack : Swift, SwiftUI (chrome) + NSView/CoreText (grille), Metal en P3. SPM, pas de .xcodeproj. macOS 14+, arm64 + x86_64.

## Découpage en phases

| Phase | Contenu | Spec |
|-|-|-|
| P1 | Terminal fonctionnel minimal : PTY, VT parser, grille CoreText, input raw, scrollback | `2026-03-19-lume-p1-terminal-design.md` |
| P2 | UX moderne : onglets, splits, recherche, thèmes TOML, 256 couleurs + true color | `2026-03-19-lume-p2-ux-design.md` |
| P3 | Différenciation : command blocks, input editor moderne, intégration Claude Code, rendu Metal | À spécifier |

Chaque phase est utilisable indépendamment. Lume peut remplacer un terminal classique dès P1.

## Décisions clés prises lors du brainstorm

### Architecture
- **CoreText en P1/P2, Metal en P3.** CoreText est suffisant pour 60fps en usage normal. Metal viendra pour les cas extrêmes (output massif).
- **SPM pur** pour P1/P2. Pas de .xcodeproj tant qu'il n'y a pas de Metal shaders. Les shaders Metal se compilent via `xcrun metal` + `xcrun metallib` en CLI si besoin.
- **Zéro dépendance externe** — y compris pour le TOML (parser minimal maison).
- **NSView custom** pour la grille (pas SwiftUI Canvas) — meilleur contrôle sur CoreText et le glyph caching.
- **CVDisplayLink ou DispatchSourceTimer** pour le throttle du rendu (pas CADisplayLink qui est iOS-only).

### Onglets & splits (P2)
- **Modèle iTerm2** : chaque onglet a son propre arbre de splits (pas le modèle tmux).
- **Layout manuel** des splits (pas NSSplitView) — récursion sur l'arbre SplitNode.
- Le titre de l'onglet suit le split actif.

### Input
- **Raw mode en P1** : tout l'input va direct au PTY. L'input editor moderne (Warp-style) viendra en P3.
- La détection de prompt (OSC 133) est hors scope jusqu'à P3.

### Config & thèmes (P2)
- Fichier TOML dans `~/.config/lume/config.toml`, pas de GUI de settings.
- 3 thèmes embarqués : **Lume Light (défaut)**, Lume Dark, Catppuccin Mocha.
- Parser TOML minimal (sous-ensemble suffisant pour le config).
- Pas de hot-reload — config lu au lancement.

### Recherche (P2)
- Incrémentale avec debounce 150ms.
- Regex via toggle (texte littéral par défaut).
- Smart case (insensible sauf si la query contient une majuscule).

## P3 — Points déjà établis (à brainstormer en détail)

Fonctionnalités prévues pour P3 :

1. **Command blocks** — chaque commande visuellement séparée (prompt + commande + output). Collapse/expand, copie de la sortie d'un bloc, navigation par blocs (Cmd+Up/Down).
2. **Input editor moderne (Warp-style)** — zone de saisie qui fonctionne comme un éditeur de texte. Multiline (Shift+Enter), sélection, undo/redo, autocomplétion basique (paths, $PATH). Nécessite la détection de prompt pour savoir quand le shell attend une commande vs un programme interactif.
3. **Intégration Claude Code** — détection automatique, rendu markdown optimisé dans la sortie, blocs de code copiables en un clic, indicateur visuel dans la tab bar, raccourci Cmd+Shift+C.
4. **Rendu Metal** — remplacement de CoreText par un renderer Metal avec glyph atlas pour performance maximale sur output massif.

Questions ouvertes pour le brainstorm P3 :
- Comment détecter le prompt de manière fiable ? (OSC 133 shell integration vs heuristique)
- Comment gérer la transition raw mode ↔ editor mode quand un programme interactif (vim, ssh) démarre ?
- Le rendu markdown de Claude Code : dans le terminal directement ou dans une vue séparée ?
- Command blocks : comment gérer les programmes interactifs qui ne suivent pas le pattern prompt/commande/output ?
