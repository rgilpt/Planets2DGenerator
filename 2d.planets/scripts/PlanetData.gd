# PlanetData.gd
# A Resource describing a planet's physical attributes.
# Attach one of these to your MapGeneratorComponent before calling generate_biome_seeds().
#
# Usage example:
#   var planet = PlanetData.new()
#   planet.planet_type  = Global.PlanetType.TERRESTRIAL
#   planet.has_atmosphere = true
#   planet.has_life       = true
#   planet.has_water      = true
#   planet.temperature    = PlanetData.Temperature.TEMPERATE
#   planet.is_volcanic    = false
#   map_generator.generate_biome_seeds(planet)

class_name PlanetData
extends Resource

# ── Enums ─────────────────────────────────────────────────────────────────────

enum Temperature { FROZEN, COLD, TEMPERATE, HOT, SCORCHING }

# ── Planet attributes ─────────────────────────────────────────────────────────

## Core type — mirrors Global.PlanetType
@export var planet_type: Global.PlanetType = Global.PlanetType.TERRESTRIAL

## Does the planet have a breathable / dense atmosphere?
@export var has_atmosphere: bool = true

## Is there biological life present?
@export var has_life: bool = true

## Does liquid water exist (oceans, lakes, rivers)?
@export var has_water: bool = true

## Surface temperature band
@export var temperature: Temperature = Temperature.TEMPERATE

## Active volcanism / lava flows
@export var is_volcanic: bool = false

## 0-1 fraction of the surface covered by water (used to weight water-biome seeds)
@export_range(0.0, 1.0) var water_coverage: float = 0.4

## 0-1 how much of the land is fertile (affects vegetation density)
@export_range(0.0, 1.0) var fertility: float = 0.5

## Random seed forwarded to the map generator (-1 = fully random)
@export var map_seed: int = -1
