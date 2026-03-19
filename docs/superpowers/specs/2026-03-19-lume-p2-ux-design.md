# Lume P2 — UX moderne

## Contexte

P2 fait suite au terminal fonctionnel minimal de P1 et ajoute les fonctionnalités qui rendent Lume agréable au quotidien : onglets, splits, recherche, thèmes configurables, et rendu couleurs complet.

Après P2, Lume est un terminal utilisable comme remplacement d'iTerm2/Terminal.app pour un usage courant.

Prérequis : P1 implémenté et fonctionnel.

## Onglets & Splits

### Modèle de données

Chaque onglet possède son propre arbre de splits (modèle iTerm2) :

```
WindowState
  └── tabs: [Tab]
       ├── title: String          # OSC 0/2 ou "zsh" par défaut
       ├── splitRoot: SplitNode   # arbre de splits
       └── activeLeaf: UUID       # split actuellement focus

SplitNode (enum récursif)
  ├── .leaf(id: UUID, session: TerminalSession)
  └── .split(axis, ratio, first, second)
       ├── axis: .horizontal | .vertical
       ├── ratio: CGFloat (0.0–1.0)
       ├── first: SplitNode
       └── second: SplitNode
```

### Raccourcis

| Action | Raccourci |
|-|-|
| Nouvel onglet | Cmd+T |
| Fermer onglet/split | Cmd+W |
| Split vertical | Cmd+D |
| Split horizontal | Cmd+Shift+D |
| Split précédent | Cmd+[ |
| Split suivant | Cmd+] |
| Onglet suivant | Cmd+Shift+] ou Ctrl+Tab |
| Onglet précédent | Cmd+Shift+[ ou Ctrl+Shift+Tab |
| Onglet par numéro | Cmd+1…9 |

### Comportement de Cmd+W

- Plusieurs splits dans l'onglet → ferme le split actif, le voisin prend l'espace
- Un seul split dans l'onglet → ferme l'onglet
- Dernier onglet avec un seul split → ferme la fenêtre

### Divider & resize

- Divider de 1pt entre les splits, draggable
- Le drag met à jour le `ratio` du `SplitNode` parent
- Ratio minimum : 0.1 (10%) pour éviter les splits invisibles

### Titre de l'onglet avec plusieurs splits

Quand un onglet contient plusieurs splits, le titre de l'onglet est celui du split actif (`activeLeaf`). Quand on switch de focus entre splits, le titre de l'onglet se met à jour.

### Focus clavier

- Seul le split `activeLeaf` reçoit les événements clavier
- Un clic dans un split le rend actif
- Un indicateur visuel subtil (bordure ou opacité) distingue le split actif des inactifs

### SplitContainer : layout manuel (pas NSSplitView)

`SplitContainer` est un `NSView` custom qui fait un layout récursif manuel de l'arbre `SplitNode` :

- Parcourt l'arbre et calcule les frames de chaque leaf en fonction de l'axe et du ratio
- Place un `SplitDivider` (NSView de 4pt, zone de hit élargie) entre chaque paire
- Le drag du divider met à jour le `ratio` et re-layout (`needsLayout = true`)
- Pas de `NSSplitView` — trop de comportements implicites (collapse, double-click, autosave) qui compliqueraient le modèle

Ce layout est simple (une récursion sur l'arbre avec subdivision des rects) et entièrement contrôlable.

### Impact sur l'architecture P1

- `MainWindow` passe de "contient un seul TerminalView" à "contient un TabBar + un SplitContainerView"
- `TerminalSession` ne change pas — chaque leaf du split tree en possède un
- Chaque split a sa propre instance de `TerminalNSView` + `TerminalSession`

## Rendu 256 couleurs + true color

### Ce qui change par rapport à P1

En P1, le parser accepte les SGR 256/truecolor mais le rendu mappe tout vers les 16 couleurs ANSI. En P2, le rendu est fidèle.

### Résolution TerminalColor → NSColor

`TerminalColor` (défini en P1) + `Theme` → `NSColor` concret :

- `.default` → `theme.foreground` / `theme.background`
- `.indexed(0...15)` → les 16 couleurs ANSI du thème (configurable par thème)
- `.indexed(16...231)` → cube 6×6×6, calculé par formule : `r = (index - 16) / 36`, `g = ((index - 16) / 6) % 6`, `b = (index - 16) % 6`, chaque composante mappée vers `[0, 0x5f, 0x87, 0xaf, 0xd7, 0xff]`
- `.indexed(232...255)` → rampe de gris, calculée : `gray = 8 + (index - 232) * 10`
- `.rgb(r,g,b)` → `NSColor(red:green:blue:alpha:)` direct

### Bold = bright

Convention standard des terminaux : quand `bold` est actif et la couleur est `.indexed(0...7)`, on utilise la couleur bright correspondante (`.indexed(8...15)`). Configurable dans le thème via `bold_is_bright = true` (défaut).

### Impact sur TerminalNSView

Minime. Le code de rendu parcourt déjà les cellules et crée des `CTLine` avec des attributs de couleur. Seule la fonction de résolution `TerminalColor → NSColor` change — elle prend maintenant un `Theme` en paramètre au lieu de mapper vers des couleurs hardcodées.

## Thèmes & configuration TOML

### Fichier de config

Chemin : `~/.config/lume/config.toml`

Créé automatiquement au premier lancement s'il n'existe pas, avec des commentaires documentant chaque option et un exemple de thème custom.

```toml
[font]
family = "SF Mono"
size = 13.0
line_spacing = 1.2

[window]
opacity = 1.0               # 0.5–1.0, clampé à ces bornes si hors range
padding = 4                 # pixels

[terminal]
scrollback = 10000
bold_is_bright = true
cursor_style = "block"      # block (rectangle plein), underline (trait bas 2px), bar (trait vertical 2px)
cursor_blink = false        # true pour un curseur clignotant (500ms on/off)

[theme]
name = "lume-light"         # lume-light, lume-dark, catppuccin-mocha, ou chemin .toml
```

### Format d'un thème

```toml
[colors]
foreground = "#3C3836"
background = "#FBF1C7"
cursor = "#3C3836"
selection = "#D5C4A1"

[colors.ansi]
black = "#282828"
red = "#CC241D"
green = "#98971A"
yellow = "#D79921"
blue = "#458588"
magenta = "#B16286"
cyan = "#689D6A"
white = "#A89984"
bright_black = "#928374"
bright_red = "#FB4934"
bright_green = "#B8BB26"
bright_yellow = "#FABD2F"
bright_blue = "#83A598"
bright_magenta = "#D3869B"
bright_cyan = "#8EC07C"
bright_white = "#EBDBB2"
```

### Thèmes embarqués

3 thèmes embarqués en dur dans le code Swift (dictionnaires statiques, pas de fichiers TOML dans le bundle) :

- **Lume Light** (défaut) — thème clair, chaleureux
- **Lume Dark** — thème sombre, confortable
- **Catppuccin Mocha** — thème populaire de la communauté

Les autres thèmes (Dracula, Solarized, One Dark) sont documentés en commentaire dans le config TOML généré, copiables par l'utilisateur.

### Parser TOML minimal

Sous-ensemble supporté :
- Commentaires (`#`)
- Paires clé/valeur : `key = "string"`, `key = 42`, `key = 3.14`, `key = true/false`
- Tables : `[section]`, `[section.subsection]`

Hors scope : datetime, arrays de tables `[[]]`, inline tables `{}`, strings multi-lignes, strings littérales `'...'`.

Couvre 100% des besoins du fichier de config de Lume.

### Rechargement

Pas de hot-reload en P2. Le config est lu au lancement. L'utilisateur doit relancer Lume pour appliquer les changements.

## Recherche dans le buffer

### UI

- `Cmd+F` ouvre une search bar en haut du split actif (overlay, ne réduit pas la grille terminal)
- Composants : champ de texte + toggle regex (`Cmd+R`) + compteur "3/42" + flèches navigation
- `Escape` ou `Cmd+F` ferme la search bar
- `Enter` → match suivant, `Shift+Enter` → match précédent
- Si l'utilisateur switch de split (clic ou Cmd+[/]), la search bar se ferme automatiquement
- Si le split est fermé (Cmd+W) pendant que la search bar est ouverte, elle est simplement détruite avec le split

### Logique

- Recherche dans le scrollback + écran visible du split actif uniquement
- Incrémental avec debounce 150ms
- Mode texte littéral par défaut, regex via toggle
- Smart case : insensible par défaut, sensible si la query contient une majuscule
- Regex invalide : le champ devient rouge, aucun crash, pas de résultats

### Rendu des highlights

- Tous les matches : highlight jaune semi-transparent (overlay sur le background de la cellule)
- Match courant (en cours de navigation) : highlight orange
- Si le match courant est hors écran visible, scroll automatique pour le montrer
- Le dirty tracking marque les lignes contenant des matches pour redraw à l'ouverture/fermeture de la recherche

### Performance

- La recherche opère sur du texte brut extrait de `TerminalState` (une string par ligne, sans attributs)
- 10 000 lignes × ~200 chars = ~2 MB — la recherche texte brut est instantanée
- Regex via `NSRegularExpression` (Foundation), pas de dépendance externe

## Structure & fichiers

### Nouveaux fichiers par rapport à P1

```
Sources/
├── Lume/
│   ├── LumeApp.swift          # (existant, inchangé)
│   └── MainWindow.swift       # (modifié : TabBar + SplitContainer)
├── Terminal/
│   ├── ... (existants, inchangés)
│   └── Search.swift           # logique de recherche (texte + regex)
├── TerminalUI/
│   ├── TerminalView.swift     # (existant, inchangé)
│   ├── TerminalNSView.swift   # (modifié : rendu couleurs via thème, highlights recherche)
│   ├── TabBar.swift           # barre d'onglets
│   ├── SplitContainer.swift   # NSView qui gère l'arbre de SplitNode
│   ├── SplitDivider.swift     # divider draggable entre splits
│   └── SearchBar.swift        # overlay de recherche
└── Config/                    # nouveau target SPM
    ├── TOMLParser.swift       # parser TOML minimal
    ├── Settings.swift         # struct Settings parsée depuis le config
    └── Theme.swift            # struct Theme (couleurs résolues)
```

### Nouveau target SPM : Config

- Lib pure Swift, zéro dépendance UI
- Dépendance de `TerminalUI` (pour les thèmes/couleurs) et de `Lume` (pour les settings)
- `Terminal` ne dépend PAS de `Config` — le cœur terminal reste indépendant

### Graphe de dépendances

```
Lume → TerminalUI → Terminal → CTerminal
Lume → Config
TerminalUI → Config
```

`Lume` lit `Settings` depuis `Config` au lancement et passe les valeurs pertinentes (scrollback size, cursor style) aux `TerminalSession` via des paramètres à la construction. `TerminalUI` lit `Theme` depuis `Config` pour le rendu des couleurs. `Terminal` ne dépend pas de `Config` — il reçoit ses paramètres en injection.

### Tests ajoutés

- **TOMLParserTests** — parsing des types supportés, erreurs sur TOML invalide, commentaires, tables imbriquées
- **SearchTests** — texte littéral, regex, smart case, matches sur plusieurs lignes, regex invalide
- **SplitNodeTests** — opérations sur l'arbre (split, close, resize ratio, navigation entre leaves)

## Hors scope P2

- Command blocks (P3)
- Input editor moderne (P3)
- Intégration Claude Code (P3)
- Rendu Metal (P3)
- Mouse tracking terminal (DECSET 1000/1002/1006)
- Hot-reload de la configuration
- Drag & drop des onglets pour réordonner
