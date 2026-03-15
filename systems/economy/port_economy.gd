class_name PortEconomy
extends RefCounted
## Per-port economy state. Tracks stock levels, pricing, and trends for each good
## available at a specific port.

const MAX_STOCK: int = 100
const STOCK_TIERS: Array[Dictionary] = [
	{"name": "Scarce",   "min_ratio": 0.0, "max_ratio": 0.2, "multiplier": 2.0, "color": Color(1.0, 0.2, 0.2)},
	{"name": "Low",      "min_ratio": 0.2, "max_ratio": 0.4, "multiplier": 1.4, "color": Color(1.0, 0.6, 0.2)},
	{"name": "Normal",   "min_ratio": 0.4, "max_ratio": 0.6, "multiplier": 1.0, "color": Color(1.0, 1.0, 1.0)},
	{"name": "Abundant", "min_ratio": 0.6, "max_ratio": 0.8, "multiplier": 0.7, "color": Color(0.5, 0.8, 1.0)},
	{"name": "Surplus",  "min_ratio": 0.8, "max_ratio": 1.01, "multiplier": 0.4, "color": Color(0.2, 0.4, 1.0)},
]

var port_id: String = ""
## Faction that controls this port (affects prices based on reputation).
var faction_id: String = ""
## Price multiplier from faction reputation (1.0 = neutral, <1.0 = friendly, >1.0 = hostile).
var reputation_modifier: float = 1.0
## good_id -> current stock (int, 0..MAX_STOCK)
var stocks: Dictionary = {}
## good_id -> price the player last saw (float). Used for trend arrows.
var last_seen_prices: Dictionary = {}


func _init(p_port_id: String = "") -> void:
	port_id = p_port_id


## Initialize this port's stock for a specific good at the given starting level.
func add_good(good_id: String, starting_stock: int) -> void:
	stocks[good_id] = clampi(starting_stock, 0, MAX_STOCK)


## Returns the current stock level for a good, or -1 if the port doesn't carry it.
func get_stock(good_id: String) -> int:
	return stocks.get(good_id, -1)


## Returns the stock ratio (0.0 to 1.0) for pricing tier calculation.
func get_stock_ratio(good_id: String) -> float:
	var stock: int = stocks.get(good_id, -1)
	if stock < 0:
		return -1.0
	return float(stock) / float(MAX_STOCK)


## Returns the pricing tier dictionary for a good based on its current stock.
func get_price_tier(good_id: String) -> Dictionary:
	var ratio := get_stock_ratio(good_id)
	if ratio < 0.0:
		return {}
	for tier in STOCK_TIERS:
		if ratio >= tier.min_ratio and ratio < tier.max_ratio:
			return tier
	# Fallback to normal
	return STOCK_TIERS[2]


## Calculates the current price for a good at this port.
## Applies stock tier multiplier and faction reputation modifier.
func calculate_price(trade_good: TradeGood) -> float:
	var tier := get_price_tier(trade_good.good_id)
	if tier.is_empty():
		return 0.0
	return float(trade_good.base_price) * tier.multiplier * reputation_modifier


## Returns the trend direction compared to last seen price.
## 1 = price went up, -1 = price went down, 0 = stable or never visited.
func get_trend(trade_good: TradeGood) -> int:
	var current_price := calculate_price(trade_good)
	var last_price: float = last_seen_prices.get(trade_good.good_id, -1.0)
	if last_price < 0.0:
		return 0
	if current_price > last_price + 0.5:
		return 1
	elif current_price < last_price - 0.5:
		return -1
	return 0


## Snapshot the current prices so the player can see trends on their next visit.
func snapshot_prices(goods_catalog: Dictionary) -> void:
	for good_id in stocks:
		var trade_good: TradeGood = goods_catalog.get(good_id)
		if trade_good:
			last_seen_prices[good_id] = calculate_price(trade_good)


## Reduce stock when player buys. Returns actual quantity bought (may be less if stock low).
func buy_stock(good_id: String, quantity: int) -> int:
	var stock: int = stocks.get(good_id, -1)
	if stock < 0:
		return 0
	var actual := mini(quantity, stock)
	stocks[good_id] = stock - actual
	return actual


## Increase stock when player sells. Returns actual quantity sold (capped at MAX_STOCK).
func sell_stock(good_id: String, quantity: int) -> int:
	var stock: int = stocks.get(good_id, -1)
	if stock < 0:
		return 0
	var room := MAX_STOCK - stock
	var actual := mini(quantity, room)
	stocks[good_id] = stock + actual
	return actual


## NPC economy tick: drift all stocks toward 50% (midpoint recovery).
func tick_recovery(recovery_amount: int = 2) -> void:
	var midpoint := MAX_STOCK / 2
	for good_id in stocks:
		var stock: int = stocks[good_id]
		if stock < midpoint:
			stocks[good_id] = mini(stock + recovery_amount, midpoint)
		elif stock > midpoint:
			stocks[good_id] = maxi(stock - recovery_amount, midpoint)
