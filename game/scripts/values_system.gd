class_name ValuesSystem
extends RefCounted

# Town-level scores (0..100) for six axes.
var value_military: float = 0.0
var value_wealth: float = 0.0
var value_science: float = 0.0
var value_culture: float = 0.0
var value_nature: float = 0.0
var value_faith: float = 0.0

# Complement pairs (adjacent, mutual boosters) and opposite pairs (across the hex).
const VALUE_COMPLEMENTS := {
	"military": ["wealth", "faith"],
	"wealth": ["military", "science"],
	"science": ["wealth", "culture"],
	"culture": ["science", "nature"],
	"nature": ["culture", "faith"],
	"faith": ["nature", "military"],
}
const VALUE_OPPOSITES := {
	"military": "culture",
	"wealth": "nature",
	"science": "faith",
	"culture": "military",
	"nature": "wealth",
	"faith": "science",
}
const VALUE_NAMES := ["military", "wealth", "science", "culture", "nature", "faith"]
const VALUE_OPPOSITE_PAIRS := [["military", "culture"], ["wealth", "nature"], ["science", "faith"]]
const VALUE_COMPLEMENT_PAIRS := [["military", "wealth"], ["military", "faith"], ["wealth", "science"], ["science", "culture"], ["culture", "nature"], ["nature", "faith"]]

func get_values() -> Dictionary:
	return {
		"military": value_military,
		"wealth": value_wealth,
		"science": value_science,
		"culture": value_culture,
		"nature": value_nature,
		"faith": value_faith,
	}

func get_value(name: String) -> float:
	match name:
		"military": return value_military
		"wealth": return value_wealth
		"science": return value_science
		"culture": return value_culture
		"nature": return value_nature
		"faith": return value_faith
	return 0.0

func set_value(name: String, amount: float) -> void:
	var v: float = clampf(amount, 0.0, 100.0)
	match name:
		"military": value_military = v
		"wealth": value_wealth = v
		"science": value_science = v
		"culture": value_culture = v
		"nature": value_nature = v
		"faith": value_faith = v

func get_value_complements(name: String) -> Array:
	if VALUE_COMPLEMENTS.has(name):
		return (VALUE_COMPLEMENTS[name] as Array).duplicate()
	return []

func get_value_opposite(name: String) -> String:
	return str(VALUE_OPPOSITES.get(name, ""))

func get_value_harmony() -> float:
	# Base contribution from each score (scaled down).
	var harmony: float = 0.0
	for n in VALUE_NAMES:
		harmony += get_value(n) * 0.1
	# Complement boost: both members of a pair at or above 50.
	var complement_boost: float = 0.0
	for pair in VALUE_COMPLEMENT_PAIRS:
		if get_value(str(pair[0])) >= 50.0 and get_value(str(pair[1])) >= 50.0:
			complement_boost += 5.0
	harmony += complement_boost
	# Opposite penalty: threshold-gated inverse when the gap exceeds 30.
	var opposite_penalty: float = 0.0
	for pair in VALUE_OPPOSITE_PAIRS:
		var a: String = str(pair[0])
		var b: String = str(pair[1])
		var gap: float = absf(get_value(a) - get_value(b))
		if gap > 30.0:
			opposite_penalty += (gap - 30.0) * 0.5
	harmony -= opposite_penalty
	return harmony

func get_value_happiness_bonus() -> float:
	return clamp(get_value_harmony() * 0.05, -5.0, 5.0)
