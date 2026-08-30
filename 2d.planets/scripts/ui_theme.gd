class_name UITheme
extends RefCounted

## Shared visual language for every spacecraft "machine overlay" panel —
## Smelter / 3D Printer / Electronics Station / Cooking Station / Science
## Lab / Biotech Lab (all LabPanel), Officer Computer, Ship Storage, Trade,
## Research, Tech Tree, Shuttle Manifest, Shuttle Panel, Survey Results,
## Eat, Sleep, Damage Report, Mission Briefing.
##
## Each of these used to declare its own local COLOR_* constants and
## hand-roll its own dim backdrop + rounded-border card StyleBoxFlat, and
## the values had drifted slightly out of sync between panels (e.g. COLOR_DIM
## ranged from Color(0.28,0.40,0.28) to Color(0.40,0.45,0.50) depending on
## the file, and one warning color went by COLOR_WARN/COLOR_CAUTION/
## COLOR_WARM across different panels for the exact same Color value). Pull
## colors from here instead of re-declaring local ones, and build a panel's
## outer frame with make_backdrop() / make_card_style() instead of
## hand-rolling a ColorRect + StyleBoxFlat per file. A panel with a genuinely
## different accent (e.g. a station-specific highlight) can still pass its
## own border_color into make_card_style() — only the chrome (background,
## alpha, corner radius, border width) is meant to be identical everywhere.


# ── Semantic palette ──────────────────────────────────────────────────────────
## Accent color for titles, active/selected state, and the default card border.
const COLOR_CYAN   := Color(0.20, 0.90, 0.90, 1.0)
## Primary body text.
const COLOR_LIGHT  := Color(0.88, 0.88, 0.88, 1.0)
## Secondary / muted text (hints, disabled-looking labels, subtitles).
const COLOR_DIM    := Color(0.40, 0.45, 0.50, 1.0)
## Field labels / keys in a "Label: value" row.
const COLOR_KEY    := Color(0.55, 0.65, 0.60, 1.0)
## Positive / success / affordable / "you have enough" states.
const COLOR_VALUE  := Color(0.20, 1.00, 0.40, 1.0)
## Caution — recoverable problems, low-but-not-empty resources.
const COLOR_WARN   := Color(1.00, 0.70, 0.20, 1.0)
## Danger — errors, critical/empty resources, destructive actions.
const COLOR_DANGER := Color(1.00, 0.25, 0.20, 1.0)


# ── Card chrome ────────────────────────────────────────────────────────────────
## Background fill for every overlay's main card/panel.
const CARD_BG            := Color(0.06, 0.08, 0.11, 0.97)
## Alpha applied to whatever border_color is passed to make_card_style().
const CARD_BORDER_ALPHA  := 0.30
const CARD_BORDER_WIDTH  := 1
const CARD_CORNER_RADIUS := 5
## Dim full-viewport backdrop shown behind a modal card.
const BACKDROP_COLOR     := Color(0.0, 0.0, 0.0, 0.65)


## Full-viewport dim backdrop behind a modal card overlay. Add this as the
## first child of the panel's CanvasLayer/Control, before the card itself.
static func make_backdrop() -> ColorRect:
	var bd := ColorRect.new()
	bd.color = BACKDROP_COLOR
	bd.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bd.mouse_filter = Control.MOUSE_FILTER_STOP
	return bd


## The standard rounded, dark, thin-bordered card style every overlay's main
## panel sits in. Pass a different border_color (e.g. a station's own accent)
## to theme one panel's border while keeping the same background, alpha,
## width and corner radius as everywhere else. Content margins are left at 0
## — callers add their own MarginContainer inside, same as the existing panels.
static func make_card_style(border_color: Color = COLOR_CYAN) -> StyleBoxFlat:
	var sty := StyleBoxFlat.new()
	sty.bg_color = CARD_BG
	sty.border_color = Color(border_color.r, border_color.g, border_color.b, CARD_BORDER_ALPHA)
	sty.set_border_width_all(CARD_BORDER_WIDTH)
	sty.set_corner_radius_all(CARD_CORNER_RADIUS)
	return sty


## Convenience: builds a PanelContainer already carrying make_card_style()
## and the given minimum size. Callers still add their own MarginContainer
## and content inside, and still parent it wherever their layout needs
## (centered wrapper, anchored band, etc.) — this only standardizes the
## card's own look, not the surrounding layout.
static func make_card(min_size: Vector2, border_color: Color = COLOR_CYAN) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = min_size
	card.add_theme_stylebox_override("panel", make_card_style(border_color))
	return card
