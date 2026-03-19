# Lume P1 — Terminal fonctionnel minimal

## Contexte

Lume est un émulateur de terminal macOS natif en Swift, léger (< 50 MB, démarrage < 500ms), 100% offline, zéro télémétrie, open source, pensé comme compagnon pour Claude Code. Il reprend les bonnes idées de Warp (blocks, éditeur moderne) sans la lourdeur.

Le projet est découpé en 3 phases :

- **P1 (ce spec)** — Terminal fonctionnel : PTY + VT parser + grille texte + input clavier + scrollback
- **P2** — UX moderne : onglets, splits, recherche, thèmes TOML, 256 couleurs + true color
- **P3** — Différenciation : command blocks, input editor moderne, intégration Claude Code, rendu Metal

Cible : macOS 14+ (Sonoma), arm64 + x86_64.

## Architecture globale

```
LumeApp (SwiftUI)
  └── MainWindow
       └── TerminalView (NSViewRepresentable wrapping TerminalNSView)
            ├── lit depuis → TerminalState (modèle observable)
            └── dessine via → CoreText

TerminalSession (contrôleur)
  ├── possède → PTY (fork + exec zsh, I/O via file descriptors)
  ├── possède → VTParser (state machine, consomme les bytes du PTY)
  ├── possède → TerminalState (grille de cellules + cursor + modes)
  └── reçoit input clavier de → TerminalView
```

**Flux de données :**

```
PTY stdout → bytes → VTParser → VTAction → TerminalState → TerminalNSView redraw
Clavier → TerminalNSView → bytes/séquences → PTY stdin
```

### Choix techniques

- **NSView custom (pas SwiftUI Canvas)** pour le rendu de la grille. SwiftUI Canvas n'a pas assez de contrôle sur CoreText et le glyph caching.
- **CoreText en P1, pas Metal.** CoreText est GPU-accéléré via Core Animation. Suffisant pour 60fps sur une grille de terminal standard. Metal viendra en P3.
- **SPM pur, pas de .xcodeproj.** En P1 il n'y a pas de Metal shaders. `swift build && swift run Lume` suffit. Si nécessaire en P3, on introduira un .xcodeproj minimal.
- **Zéro dépendance externe.** Tout est stdlib Swift + frameworks système (AppKit, CoreText, Darwin).

## PTY & Session

### PTY.swift

Wrapper autour de `forkpty()` :

- Fork un process enfant qui exec `/bin/zsh -l` (login shell pour charger .zprofile/.zshrc)
- Expose le master file descriptor pour lire stdout et écrire stdin
- Configure le terminal size (`TIOCSWINSZ`) à l'init et quand la fenêtre resize
- Lecture asynchrone via `DispatchIO` sur le master fd (non-bloquant)
- Propage `SIGWINCH` au process enfant lors du resize
- Détecte la terminaison du process enfant (`waitpid` sur un thread dédié) pour fermer la session
- **Cleanup :** ferme le master fd et récolte le child process au `deinit`. Sur quit de l'app, envoie `SIGHUP` aux process enfants actifs avant de fermer les fds pour éviter les zombies.
- **Erreurs :** si `forkpty` échoue (limite de fds), log l'erreur et refuse de créer la session. Si `exec` échoue dans le child, `_exit(1)` immédiatement.

`forkpty` est une API C bridgée via un target SPM C dédié (`CTerminal`) qui expose `<util.h>`.

### TerminalSession.swift

Orchestre PTY + Parser + State :

- Crée le PTY, le VTParser, et le TerminalState
- Boucle de lecture : bytes du PTY → `vtParser.feed(data)` → applique les `VTAction` sur `terminalState`
- Méthode `sendInput(_ data: Data)` pour écrire au PTY
- Gère le lifecycle : start, resize, close
- Environnement du shell : hérite du process parent + force `TERM=xterm-256color` + `LANG=en_US.UTF-8`

**Throttling :** Si le PTY crache beaucoup de données d'un coup (ex: `cat` gros fichier), on bufferise et on met à jour la vue une seule fois par frame (~60Hz via `CVDisplayLink` ou `DispatchSourceTimer`).

## VT Parser

State machine basée sur le modèle de Paul Flo Williams (vt100.net/emu/dec_ansi_parser).

### États

- `ground` — caractères imprimables, écriture directe dans la grille
- `escape` — après ESC (0x1B), attend le caractère suivant
- `csiEntry` / `csiParam` / `csiIntermediate` — séquences CSI (ESC [ ...)
- `oscString` — séquences OSC (ESC ] ...) pour titre de fenêtre
- `utf8` — accumulation des bytes d'un codepoint multi-byte

### Séquences gérées en P1

| Type | Séquences | Usage |
|-|-|-|
| Cursor | CUU/CUD/CUF/CUB, CUP, CHA, VPA | Mouvement du curseur |
| Erase | ED (0/1/2), EL (0/1/2) | Effacement écran/ligne |
| SGR | bold, dim, italic, underline, inverse, reset, couleurs 8/16/256/truecolor (parser accepte tout, rendu P1 mappe vers les 16 couleurs ANSI de base) | Attributs visuels |
| Mode | DECSET/DECRST 1049 (alternate screen), 25 (cursor visible), 2004 (bracketed paste) | Modes terminaux |
| OSC | 0/1/2 (titre fenêtre) | Titre de l'onglet |
| Scroll | SU/SD, LF avec scroll, DECSTBM (scroll region) | Défilement |
| Tabs | HT, tab stops | Tabulations |
| CR/LF/BS | Contrôles de base | Retour chariot, newline, backspace |

### Hors scope P1

- Mouse tracking (DECSET 1000/1002/1006)
- Sixel/Kitty graphics
- OSC 133 (shell integration / prompt detection)
- Ligatures

### Architecture interne

Le parser ne touche pas à TerminalState directement — il émet des actions typées (`enum VTAction`) que TerminalSession applique sur le state. Cela permet de tester le parser indépendamment (on vérifie les actions émises sans avoir besoin d'un state).

## Grille & Rendu

### TerminalState

- Grille de `Cell` : chaque cellule = `Character` + attributs (fg, bg, bold, italic, underline, inverse)
- Dimensions : `columns × rows`, recalculées au resize
- Curseur : position `(x, y)` + visibilité
- Scrollback : buffer circulaire de lignes au-dessus de l'écran visible (défaut 10 000 lignes)
- Alternate screen : deuxième grille complète, activée par DECSET 1049, pas de scrollback en alternate
- Scroll region : `topMargin / bottomMargin` pour DECSTBM
- Dirty tracking : `Set<Int>` de lignes modifiées depuis le dernier rendu

### Cell

```swift
struct Cell {
    var character: Character  // " " par défaut
    var fg: TerminalColor     // enum: default, indexed(0-255), rgb(r,g,b)
    var bg: TerminalColor
    var attributes: CellAttributes  // OptionSet: bold, dim, italic, underline, inverse
    var width: UInt8          // 1 pour normal, 2 pour wide (CJK, emoji)
}
```

### Rendu (TerminalNSView + CoreText)

- `draw(_ dirtyRect:)` parcourt les lignes marquées dirty
- Chaque ligne → `CTLine` via CoreText avec les attributs de style
- Caractères wide (CJK, emoji) occupent 2 colonnes — cellule suivante marquée "continuation"
- Police : `NSFont.monospacedSystemFont(ofSize:weight:)` par défaut
- Background : `fillRect` par runs de même couleur bg
- Curseur : rectangle inversé (block cursor) à la position courante
- Scrollback : TerminalNSView gère le scroll lui-même via `scrollWheel(with:)` (pas d'encapsulation dans NSScrollView — trop de complexité pour le viewport terminal). Le scroll ajuste un offset dans le scrollback buffer et trigger un redraw.

### Performance P1

- Dirty tracking limite le redessin aux lignes modifiées
- CoreText cache les CTFont et font descriptors en interne
- Suffisant pour un usage normal

## Input & Fenêtre

### Input clavier

Mode raw en P1 : toutes les touches vont directement au PTY.

`keyDown(with:)` sur le NSView convertit les événements en bytes/séquences :

- Caractères normaux → UTF-8 bytes
- Enter → `\r`, Backspace → `\x7f`, Tab → `\t`
- Flèches → séquences CSI (ESC [A/B/C/D)
- Modificateurs : Ctrl+C → `\x03`, Ctrl+D → `\x04`, etc.
- Bracketed paste : quand mode 2004 actif, paste encadré par `ESC [200~` / `ESC [201~`
- IME : système macOS via `insertText(_:replacementRange:)` pour saisie CJK

### Sélection de texte (OS-level, pas mouse tracking terminal)

La sélection de texte est gérée côté macOS (NSView mouseDown/mouseDragged), pas via le protocole de mouse reporting du terminal (DECSET 1000/1002/1006 qui est hors scope P1). C'est la même distinction que dans Terminal.app ou iTerm2 quand le mouse reporting n'est pas activé.

- Clic + drag sélectionne des caractères
- Double-clic sélectionne un mot, triple-clic une ligne
- Cmd+C copie la sélection, Cmd+V paste (avec bracketed paste si activé)

### Fenêtre

- Une seule fenêtre en P1, pas d'onglets ni splits
- Contient juste le TerminalView (NSViewRepresentable)
- Resize → recalcul columns × rows → resize PTY → SIGWINCH
- Titre mis à jour via OSC 0/2 du shell
- Taille minimum : 80×24 caractères (enforced via `window.minSize` calculée à partir de la taille de cellule)

## Structure SPM

```
Lume/
├── Package.swift
├── Sources/
│   ├── Lume/                    # Executable target (SwiftUI app)
│   │   ├── LumeApp.swift        # @main, WindowGroup
│   │   └── MainWindow.swift     # Fenêtre contenant le TerminalView
│   ├── Terminal/                # Library target (cœur terminal)
│   │   ├── PTY.swift
│   │   ├── VTParser.swift
│   │   ├── VTAction.swift       # enum des actions émises par le parser
│   │   ├── TerminalSession.swift
│   │   ├── TerminalState.swift
│   │   └── Cell.swift
│   ├── TerminalUI/              # Library target (rendu)
│   │   ├── TerminalView.swift   # NSViewRepresentable
│   │   └── TerminalNSView.swift # NSView custom avec CoreText
│   └── CTerminal/               # C target (bridge pour forkpty)
│       ├── include/
│       │   └── CTerminal.h      # #include <util.h> pour forkpty
│       └── CTerminal.c          # fichier vide (juste le header)
├── Tests/
│   └── TerminalTests/
│       ├── VTParserTests.swift
│       └── TerminalStateTests.swift
└── Resources/                   # (vide en P1)
```

**Targets SPM :**

- `CTerminal` — target C, expose forkpty/openpty à Swift
- `Terminal` — lib pure Swift, zéro dépendance UI, testable unitairement
- `TerminalUI` — lib SwiftUI/AppKit, dépend de Terminal
- `Lume` — executable, dépend de TerminalUI, point d'entrée de l'app

**Build & run :** `swift build && swift run Lume`

## Tests

- **VTParserTests** — vérifie que les séquences d'échappement émettent les bonnes VTAction (cursor move, SGR, erase, mode changes)
- **TerminalStateTests** — vérifie que les actions appliquées produisent le bon état de grille (écriture de caractères, scroll, erase, alternate screen)

## Hors scope P1

- Onglets et splits (P2)
- Thèmes et configuration TOML (P2)
- Recherche dans le buffer (P2)
- 256 couleurs et true color dans le rendu (P2, le parser les supporte mais le rendu utilisera les couleurs ANSI 16 de base en P1)
- Command blocks (P3)
- Input editor moderne (P3)
- Intégration Claude Code (P3)
- Rendu Metal (P3)
