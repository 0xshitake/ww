class_name TradeGood
extends Resource
## A tradeable commodity. Defined as .tres resource files in data/goods/.

enum WeightClass { LIGHT, MEDIUM, HEAVY }

@export var good_id: String = ""
@export var good_name: String = ""
@export var base_price: int = 0
@export var weight: int = 1
@export var weight_class: WeightClass = WeightClass.MEDIUM
@export var description: String = ""
