class_name CoinView
extends Node2D
## Affichage seul d'une pièce d'or chez l'invité (même dessin que GoldField).

## Valeur de la pièce.
var amount: int = 0


func _draw() -> void:
	draw_circle(Vector2.ZERO, GoldField.COIN_RADIUS, GoldField.COIN_COLOR)
	draw_arc(Vector2.ZERO, GoldField.COIN_RADIUS, 0.0, TAU, 24, GoldField.COIN_OUTLINE_COLOR, 1.5)
