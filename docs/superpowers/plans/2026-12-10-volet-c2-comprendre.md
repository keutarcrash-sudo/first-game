# Volet C2 — Comprendre le jeu : Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Des descriptions claires (combos générés, textes relus), le niveau du héros visible avec une barre de progression, et la désignation au clic sur la zone touchable.

**Architecture:** Deux petites règles pures — `ComboText` (phrase d'un combo depuis ses données) et `SkillWeb.level_progress` (niveau, avancée, besoin) — alimentent l'interface. Une barre réutilisable `HeroLevelBar` s'affiche sur les écrans concernés. Les descriptions sont réécrites dans les fichiers de données.

**Tech Stack:** Godot 4.7.2 / GDScript typé ; JSON dans `assets/data/`.

**Spec:** `docs/superpowers/specs/2026-12-10-volet-c2-comprendre-design.md`.

## Global Constraints

- Ligne de combo générée : « Combo : un ennemi <état> touché par <source> prend ×<multiplicateur> dégâts » ; états : marked → « marqué », slowed → « ralenti », burning → « en feu », frozen → « gelé », wet → « trempé », stunned → « étourdi » ; sources : cannon → « un canon », hero → « tes tirs » ; multiplicateur sans zéro inutile (×2, ×1,5). `combines_with` n'est plus affiché.
- Barre : « Niv. N », remplissage = cristaux gagnés depuis le début du niveau / cristaux nécessaires pour le suivant, texte « x / y cristaux → niv. N+1 ».
- Bannière de niveau : « NIVEAU N ! +1 case dans l'arbre ».
- Aide « ? » de la toile (3 lignes) : « Chaque vague réussie rapporte des cristaux au héros joué (plus si le cristal arrive en bonne santé). » / « Les cristaux achètent des cases ; le total gagné fait monter le niveau du héros. » / « Chaque niveau donne une case de plus à poser. Il n'y a pas de niveau maximum. »
- Aucune valeur de jeu ne change.
- Données JSON validées ; interface en code ; pas d'autoload ; aucun `uid=`/`.uid`/`.import` ; `##` et typage statique.

## Review Focus

1. **Combo inconnu ou état non listé** : pas d'erreur, une phrase générique « Combo : <nom du combo> ». → Task 1 (`combo_text_check`).
2. **Plusieurs niveaux d'un coup** (F7 ou grosse vague) : une seule bannière avec le dernier niveau atteint ; la barre affiche le bon niveau. → Task 3.
3. **Héros jamais joué** (0 cristal) : « Niv. 1 · 0 / 20 ». → Task 3 (`skill_web_check`).
4. **Description en désaccord avec l'effet** après la relecture : chaque chiffre écrit correspond à la valeur de l'effet. → Task 2 (script de contrôle).

## Vérification

Godot indisponible ici : contrôles écrits et relus, lancés par l'utilisateur ; partie de l'utilisateur V-1…V-4 (fin de Task 3).

---

### Task 1: Lignes de combo générées et désignation au clic

**Files:**
- Create: `src/procs/combo_text.gd`, `tests/unit/cards/combo_text_check.gd`
- Modify: `src/procs/proc_rules.gd` (accès en lecture aux données d'un combo par id, si absent), `src/cards/card_choice_screen.gd` (lignes générées pour chaque effet `unlock_combo` de la carte, à la place de `combines_with`), `src/enemies/enemy.gd` (`func hit_radius() -> float` public), `src/towers/target_designator.gd` (portée du clic = `hit_radius()` + marge), `src/ui/cursor_controller.gd` (survol = `hit_radius()`)

**Interfaces:**
- Produces: `class_name ComboText extends RefCounted` : `static func describe(combo: Dictionary) -> String` ; `ProcRules.combo_data(combo_id: String) -> Dictionary` (vide si inconnu) ; `Enemy.hit_radius() -> float`.

- [ ] **Step 1: Write `combo_text_check.gd`** (`COMBO TEXT OK`) : `marque_canon` → « Combo : un ennemi marqué touché par un canon prend ×2 dégâts » ; `frost_cannon` → « … ralenti … un canon … ×3 … » ; `feu_heros` → « … en feu touché par tes tirs prend ×2 dégâts » ; multiplicateur 1.5 → « ×1,5 » ; état inconnu → « Combo : <display_name> » ; dictionnaire vide → « » sans erreur.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement.** **Step 4: Run, expect `COMBO TEXT OK`.**
- [ ] **Step 5: Commit** `feat: lignes de combo claires et désignation au clic sur la zone touchable`.

### Task 2: Relecture de tous les textes

**Files:**
- Modify: `assets/data/cards.json`, `assets/data/items.json`, `assets/data/skill_web.json`, `assets/data/abilities.json`, `assets/data/specializations.json` (descriptions seulement)
- Create: `tools/text_audit/check_descriptions.py` (script de contrôle : pour chaque carte, objet et case, liste les nombres des effets et signale les descriptions qui ne citent pas un nombre d'effet attendu)

- [ ] **Step 1: Write the audit script** et le lancer : il liste les textes suspects.
- [ ] **Step 2: Réécrire** chaque description suspecte ou vague : dire précisément quoi (qui est touché, combien, combien de temps), avec les vrais chiffres (fractions en %, durées en s) ; phrases courtes ; même style que les meilleures existantes. Ne toucher à aucune valeur ni clé autre que `description`.
- [ ] **Step 3: Relancer le script** : plus aucun texte signalé (ou justification listée pour chaque exception).
- [ ] **Step 4: Run** les checks existants (catalogues de cartes, objets, toile) : toujours OK.
- [ ] **Step 5: Commit** `docs: descriptions claires des cartes, objets, cases et compétences`.

### Task 3: Niveau du héros visible

**Files:**
- Create: `src/meta/hero_level_bar.gd`
- Modify: `src/meta/skill_web.gd` (`level_progress`), `tests/unit/meta/skill_web_check.gd`, `src/specs/specialization_choice_screen.gd` (barre par héros, à la place de « Niveau N »), `src/meta/skill_web_screen.gd` (barre en haut + bouton « ? » et ses 3 lignes), `src/meta/death_screen.gd` (barre avant → après), `src/game/main.gd` (fin de vague : barre avec « +N cristaux » et bannière de niveau ; niveaux avant/après la partie pour l'écran de mort)

**Interfaces:**
- Produces: `SkillWeb.level_progress(earned: int) -> Dictionary` (`{ "level": int, "current": int, "needed": int }` — cristaux gagnés depuis le début du niveau et nécessaires pour le suivant) ; `class_name HeroLevelBar extends Control` : `func show_progress(progress: Dictionary) -> void`, `func animate_to(from: Dictionary, to: Dictionary) -> void`.

- [ ] **Step 1: Write the checks** : `level_progress(0)` → `{1, 0, 20}` ; `(19)` → `{1, 19, 20}` ; `(20)` → `{2, 0, 25}` ; `(50)` → `{3, 5, 30}`.
- [ ] **Step 2: Run, expect FAIL.** **Step 3: Implement** (bannière de niveau : une seule par fin de vague, avec le dernier niveau atteint ; écrans en pause : `PROCESS_MODE_ALWAYS` comme le reste).
- [ ] **Step 4: Run, expect `SKILL WEB OK`.**
- [ ] **Step 5: Commit** `feat: niveau du héros visible avec barre de progression`.
- [ ] **Step 6: Partie de l'utilisateur** :
  - V-1 : une carte à combo → phrase claire avec le bon multiplicateur.
  - V-2 : lire plusieurs cartes, objets et cases → chaque texte dit ce qu'il fait avec ses chiffres.
  - V-3 : choix du héros, fin de vague, écran de mort, toile → barre juste ; passer un niveau (F7) → bannière ; bouton « ? » de la toile.
  - V-4 : cliquer sur le dessin d'un ennemi pour le désigner → ça marche sans viser le centre.
