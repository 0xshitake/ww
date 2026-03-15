# 20 -- Market UI

## 1. Purpose and Design Intent

The Market UI (`MarketScreen`) is the player's primary interface for buying and selling trade goods. It is a modal overlay that opens automatically when the player docks at a port and closes when they depart or press Escape. The UI displays real-time pricing, stock levels, trends, and the player's current cargo and gold.

Design goals:

- **Immediate context.** The market opens on dock, so the player immediately sees what is available. No menu navigation required.
- **Information-rich.** Every column (price, stock, trend, held quantity) gives the player data for trade decisions without needing to memorize or write things down.
- **Real-time updates.** NPC economy ticks and reputation changes are reflected live while the market is open, via signal subscriptions.
- **Bulk trading.** Shift-click for 5 units reduces tedium for large purchases.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ui/market_screen.gd` | Full MarketScreen implementation (CanvasLayer) |
| `scenes/ui/cargo_panel.gd` | Companion HUD panel (hidden while market is open) |

## 3. State Variables

| Name | Type | Range | Default | Location |
|---|---|---|---|---|
| `_port_id` | `String` | Current port ID or "" | `""` | MarketScreen |
| `_is_open` | `bool` | true/false | `false` | MarketScreen |
| `_panel` | `PanelContainer` | -- | Created in `_create_ui()` | MarketScreen |
| `_title_label` | `Label` | -- | "Market" | MarketScreen |
| `_gold_label` | `Label` | -- | "Gold: 500" | MarketScreen |
| `_cargo_label` | `Label` | -- | "Cargo: 0/120 tons" | MarketScreen |
| `_cargo_bar` | `ProgressBar` | 0..CARGO_CAPACITY | 0 | MarketScreen |
| `_goods_container` | `VBoxContainer` | -- | Empty | MarketScreen |
| `_close_button` | `Button` | -- | "X" | MarketScreen |
| `_good_rows` | `Dictionary` | `{ good_id: { controls } }` | `{}` | MarketScreen |
| `_market_open` | `bool` | true/false | `false` | CargoPanel |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `layer` | `10` | CanvasLayer z-order | Above HUD (CargoPanel is layer 5). Ensures market renders on top. |
| `PANEL_WIDTH` | `700` | pixels | Wide enough for all columns plus margins. |
| `PANEL_HEIGHT` | `520` | pixels | Tall enough for ~12 good rows plus header and status bar. |
| `FONT_SIZE_TITLE` | `22` | pixels | Port name in market title. |
| `FONT_SIZE_NORMAL` | `15` | pixels | Good names, prices, held quantities. |
| `FONT_SIZE_SMALL` | `13` | pixels | Column headers, stock numbers, hints. |
| `ROW_HEIGHT` | `36` | pixels | Minimum height per good row. Provides comfortable click targets. |
| Backdrop color | `(0.0, 0.0, 0.0, 0.5)` | RGBA | Semi-transparent black. Dims the game world behind the market. |
| Bulk buy/sell quantity | `5` | units | Shift-click multiplier. Balance between convenience and precision. |

### Column Layout

| Column | Header Text | Width (px) | Content |
|---|---|---|---|
| Good | "Good" | 120 | Good display name |
| Price | "Price" | 70 | Current price in gold, colored by tier |
| Stock | "Stock" | 110 | Progress bar (70px) + numeric label |
| Trend | "Trend" | 45 | Arrow: "^" (red, up), "v" (green, down), "-" (gray, stable) |
| Buy | "" (no header) | 60 | "Buy" button |
| Sell | "" (no header) | 60 | "Sell" button |
| Held | "Held" | 50 | Player's quantity of this good (blank if 0) |

**Total minimum width:** 120 + 70 + 110 + 45 + 60 + 60 + 50 = 515px, plus column spacing (4px * 6 gaps = 24px) = 539px. The 700px panel width leaves 161px for margins (20px left + 20px right = 40px, plus padding within the panel container).

## 5. Formulas and Algorithms

### 5.1 Market Open Flow

```
GameEvents.player_docked(port_id)
    |
    v
MarketScreen._on_player_docked(port_id)
    |
    v
_open_market(port_id)
    |
    +-- Set _port_id = port_id
    +-- Set _title_label.text = "{Port Name} Market"
    +-- _populate_goods()
    |       +-- Clear _goods_container
    |       +-- Get PortEconomy for current port
    |       +-- Sort good_ids alphabetically by good_name
    |       +-- For each good: _create_good_row()
    |       +-- _update_all_rows()
    +-- _panel.visible = true
    +-- _is_open = true
```

Port name formatting: `port_id.replace("_", " ").capitalize()`. Example: `"port_royal"` becomes `"Port Royal"`.

### 5.2 Market Close Flow

Triggered by either departure or Escape key:

```
GameEvents.player_departed(port_id)     OR     Esc key pressed
    |                                               |
    v                                               v
_on_player_departed()                      _unhandled_input()
    |                                               |
    +--------->  _close_market()  <-----------------+
                     |
                     +-- _panel.visible = false
                     +-- _is_open = false
                     +-- _port_id = ""
```

When closed via Escape, `get_viewport().set_input_as_handled()` is called to prevent the event from propagating to other nodes.

### 5.3 Row Update Algorithm

`_update_all_rows()` refreshes every visible row:

```
For each good_id in _good_rows:
    1. Get TradeGood from catalog
    2. Get stock from PortEconomy
    3. Calculate price via port_econ.calculate_price(trade_good)
    4. Get tier via port_econ.get_price_tier(good_id)
    5. Get trend via port_econ.get_trend(trade_good)

    6. Price label: "{ceili(price)} g", colored by tier.color
    7. Stock bar: value = stock (0..100)
    8. Stock label: str(stock)
    9. Trend label:
       - trend > 0: "^" in red (1.0, 0.3, 0.3) -- price went up
       - trend < 0: "v" in green (0.3, 1.0, 0.3) -- price went down
       - trend == 0: "-" in gray (0.6, 0.6, 0.6) -- stable/unknown
    10. Buy button: disabled = !EconomyManager.can_buy(good_id)
    11. Sell button: disabled = !EconomyManager.can_sell(good_id)
    12. Held label: str(held_qty) if > 0, else ""
```

**Worked example -- Rum at Havana, stock=35, neutral, player holds 5:**

| Column | Value | Color |
|---|---|---|
| Good | "Rum" | Default |
| Price | "22 g" | Orange (Low tier: 15 * 1.4 = 21.0, ceili = 21... wait, stock=35, ratio=0.35, tier=Low, 15*1.4=21.0, ceili=21) | Actually "21 g" | Orange (1.0, 0.6, 0.2) |
| Stock | Bar at 35/100, label "35" | -- |
| Trend | "-" | Gray (first visit, no last_seen_prices) |
| Buy | [Buy] enabled | -- |
| Sell | [Sell] enabled (player has 5) | -- |
| Held | "5" | -- |

Correction on the price: stock=35, ratio=0.35, this falls in Low tier (0.2..0.4), multiplier=1.4. Price = 15 * 1.4 * 1.0 = 21.0. ceili(21.0) = 21. Display: "21 g".

### 5.4 Buy Button Handler

```gdscript
func _on_buy_pressed(good_id: String, base_qty: int) -> void:
    var qty := base_qty                    # base_qty = 1
    if Input.is_key_pressed(KEY_SHIFT):
        qty = 5                            # bulk: 5 units
    EconomyManager.buy_good(good_id, qty)
    _update_all_rows()
```

**Worked example -- Shift-clicking Buy on Silk:**
1. `qty = 5`
2. `EconomyManager.buy_good("silk", 5)` -- buys up to 5, limited by stock/gold/weight
3. `_update_all_rows()` -- refreshes all prices, stock bars, held quantities
4. Additionally, `buy_good()` emits `cargo_changed` and `price_updated`, which trigger `_on_cargo_changed()` and `_on_price_updated()`, each also calling `_update_all_rows()`.

This means `_update_all_rows()` is called up to 3 times for a single buy action (once directly, once from cargo_changed, once from price_updated). Redundant but harmless -- the result is the same.

### 5.5 Sell Button Handler

```gdscript
func _on_sell_pressed(good_id: String, base_qty: int) -> void:
    var qty := base_qty
    if Input.is_key_pressed(KEY_SHIFT):
        qty = 5
    EconomyManager.sell_good(good_id, qty)
    _update_all_rows()
```

Same pattern as buy, but calls `sell_good()`.

### 5.6 Status Bar Update

```gdscript
func _update_status_bar() -> void:
    _gold_label.text = "Gold: %d" % EconomyManager.player_gold
    var used: int = EconomyManager.cargo_weight_used
    var cap: int = EconomyManager.CARGO_CAPACITY
    _cargo_label.text = "Cargo: %d/%d tons" % [used, cap]
    _cargo_bar.value = used
```

Note: The status bar references `EconomyManager.CARGO_CAPACITY` (the constant 120), not `EconomyManager.get_cargo_capacity()` (which queries ShipManager). This means the cargo bar max and label denominator show 120 regardless of actual ship type. This is a known display bug.

### 5.7 Goods Sorting

Goods are sorted alphabetically by `good_name` for consistent display order:

```gdscript
good_ids.sort_custom(func(a, b):
    var ga: TradeGood = EconomyManager.goods_catalog.get(a)
    var gb: TradeGood = EconomyManager.goods_catalog.get(b)
    if ga and gb:
        return ga.good_name < gb.good_name
    return a < b
)
```

Fallback to `good_id` comparison if a TradeGood resource is missing from the catalog.

### 5.8 Real-Time Signal Updates

While the market is open, two signals trigger full row updates:

**price_updated** (from NPC tick or reputation change):
```gdscript
func _on_price_updated(port_id: String, _good_id: String, _new_price: float) -> void:
    if _is_open and port_id == _port_id:
        _update_all_rows()
```

**cargo_changed** (from external cargo modifications):
```gdscript
func _on_cargo_changed(_cargo: Dictionary) -> void:
    if _is_open:
        _update_all_rows()
```

Both check `_is_open` to avoid updating an invisible market panel.

## 6. Signal Contract

| Direction | Signal | Parameters | Context |
|---|---|---|---|
| Subscribes | `GameEvents.player_docked` | `(port_id)` | Opens the market |
| Subscribes | `GameEvents.player_departed` | `(port_id)` | Closes the market |
| Subscribes | `GameEvents.price_updated` | `(port_id, good_id, new_price)` | Refreshes rows if this port and market is open |
| Subscribes | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | Refreshes rows if market is open |

MarketScreen emits no signals of its own. It calls `EconomyManager.buy_good()` and `sell_good()` directly, which in turn emit the relevant signals.

### CargoPanel Signal Contract

| Direction | Signal | Parameters | Context |
|---|---|---|---|
| Subscribes | `GameEvents.player_docked` | `(port_id)` | Hides panel (market takes over) |
| Subscribes | `GameEvents.player_departed` | `(port_id)` | Shows panel, updates display |
| Subscribes | `GameEvents.cargo_changed` | `(cargo: Dictionary)` | Updates display if market is not open |
| Subscribes | `GameEvents.trade_completed` | `(port_id, good_id, quantity, is_buy)` | Always updates display (stays fresh for market close) |

## 7. State Machines and Transitions

### Market Screen State Machine

```
CLOSED (_is_open = false, _panel.visible = false)
    |
    | GameEvents.player_docked
    v
OPEN (_is_open = true, _panel.visible = true)
    |
    +-- price_updated --> _update_all_rows()
    +-- cargo_changed --> _update_all_rows()
    +-- Buy pressed --> EconomyManager.buy_good() --> _update_all_rows()
    +-- Sell pressed --> EconomyManager.sell_good() --> _update_all_rows()
    |
    | GameEvents.player_departed  OR  Esc key
    v
CLOSED
```

### CargoPanel Visibility

```
VISIBLE (_market_open = false, _panel.visible = true)
    |
    | GameEvents.player_docked
    v
HIDDEN (_market_open = true, _panel.visible = false)
    |
    | GameEvents.player_departed
    v
VISIBLE (updates display on transition)
```

CargoPanel hides when the market is open to avoid UI clutter. It still processes `trade_completed` signals to stay up-to-date for when the market closes.

## 8. Edge Cases and Boundary Behavior

| Edge Case | Behavior |
|---|---|
| Port has no goods (empty stocks) | `_populate_goods()` creates no rows. Market shows empty list with headers and status bar. |
| Port economy missing for current port | `EconomyManager.get_current_port_economy()` returns null. `_populate_goods()` returns early. Empty market. |
| TradeGood not in catalog for a stocked good | `_populate_goods()` skips it (`if not trade_good: continue`). Row not created. |
| Buy button pressed with Shift but only 2 in stock | `buy_good("silk", 5)` internally limits to `mini(5, available_stock)`. Only buys what is available. |
| Buy button pressed when gold insufficient for full qty | Per-unit loop stops when gold runs out. Partial purchase. |
| Sell button pressed with Shift but player holds only 3 | `sell_good("rum", 5)` limits to `mini(5, 3)`. Sells 3. |
| Esc pressed while market is closed | `_unhandled_input()` checks `_is_open` first. No action taken. |
| Multiple player_docked signals without departed | `_open_market()` called again. Repopulates goods for new port. Old rows freed by `queue_free()`. |
| price_updated for a different port | Filtered by `port_id == _port_id` check. Ignored. |
| cargo_changed when market is closed | Filtered by `_is_open` check. Ignored. |
| `_update_all_rows()` called 3x per buy | Each call reads current state. Result is identical all 3 times. Mild performance waste but functionally correct. |
| Cargo bar max uses CARGO_CAPACITY (120) not actual ship capacity | Display shows incorrect max for Sloop (80) or Frigate (200). Bar may appear underfilled or overfilled. |

## 9. Data Format

### 9.1 Good Row Controls Dictionary

Each entry in `_good_rows`:

```
_good_rows["rum"] = {
    "price_label": Label,
    "stock_bar": ProgressBar,
    "stock_label": Label,
    "trend_label": Label,
    "buy_btn": Button,
    "sell_btn": Button,
    "held_label": Label,
}
```

### 9.2 UI Node Tree (simplified)

```
MarketScreen (CanvasLayer, layer=10)
  +-- ColorRect (backdrop, full-screen, alpha=0.5)
  +-- CenterContainer (full-screen)
      +-- PanelContainer (700x520)
          +-- MarginContainer (20px sides, 16px top/bottom)
              +-- VBoxContainer (separation=8)
                  +-- HBoxContainer (title row)
                  |   +-- Label (_title_label: "Port Royal Market")
                  |   +-- Button (_close_button: "X")
                  +-- HSeparator
                  +-- HBoxContainer (column headers)
                  |   +-- Label "Good" (120px)
                  |   +-- Label "Price" (70px)
                  |   +-- Label "Stock" (110px)
                  |   +-- Label "Trend" (45px)
                  |   +-- Label "" (60px, Buy column)
                  |   +-- Label "" (60px, Sell column)
                  |   +-- Label "Held" (50px)
                  +-- ScrollContainer (300px min height)
                  |   +-- VBoxContainer (_goods_container)
                  |       +-- HBoxContainer (per-good row, ROW_HEIGHT=36)
                  |       +-- HBoxContainer ...
                  |       +-- ...
                  +-- HSeparator
                  +-- HBoxContainer (bottom bar, separation=24)
                      +-- Label (_gold_label: "Gold: 500")
                      +-- HBoxContainer (separation=8)
                      |   +-- Label (_cargo_label: "Cargo: 0/120 tons")
                      |   +-- ProgressBar (_cargo_bar: 150x18)
                      +-- Label ("[Esc to close]", gray)
```

### 9.3 CargoPanel Node Tree (simplified)

```
CargoPanel (CanvasLayer, layer=5)
  +-- Control (anchored bottom-right)
      +-- PanelContainer (200px wide)
          +-- MarginContainer (12px sides, 10px top/bottom)
              +-- VBoxContainer (separation=6)
                  +-- Label "Cargo Hold" (title)
                  +-- HSeparator
                  +-- Label (_gold_label: "Gold: 500")
                  +-- HBoxContainer
                  |   +-- Label (_cargo_label: "0/120 tons")
                  |   +-- ProgressBar (_cargo_bar: 80x14)
                  +-- HSeparator
                  +-- VBoxContainer (_goods_list)
                      +-- Label "Empty hold" (or per-good rows)
```

## 10. Configuration and Tuning Guide

### Panel Size

- `PANEL_WIDTH = 700`: Reduce to 600 for smaller screens. May need to shrink column widths proportionally. Below 550 will cause column overlap.
- `PANEL_HEIGHT = 520`: Reduce to 400 if fewer than 8 goods per port. Below 350, the scroll container becomes too small.

### Font Sizes

| Element | Current | Minimum Readable | Maximum Before Overflow |
|---|---|---|---|
| Title | 22 | 16 | 28 |
| Normal (names, prices) | 15 | 12 | 18 |
| Small (headers, hints) | 13 | 10 | 15 |

### Bulk Quantity

Currently hardcoded to 5 units on Shift-click. To change:
- Modify the `qty = 5` line in `_on_buy_pressed()` and `_on_sell_pressed()`.
- Consider adding Ctrl-click for 10 units, or a quantity input field.

### Row Height

`ROW_HEIGHT = 36` provides comfortable spacing. Reduce to 28 for denser display (more goods visible without scrolling). Below 24, buttons become difficult to click.

### Color Scheme

| Element | Current Color | Purpose |
|---|---|---|
| Gold label | (1.0, 0.85, 0.2) | Yellow-gold for wealth indicator |
| Trend up | (1.0, 0.3, 0.3) | Red for price increase (bad for buyer) |
| Trend down | (0.3, 1.0, 0.3) | Green for price decrease (good for buyer) |
| Trend stable | (0.6, 0.6, 0.6) | Gray for no change |
| Column headers | (0.7, 0.7, 0.7) | Light gray, subtle |
| Esc hint | (0.5, 0.5, 0.5) | Dark gray, unobtrusive |
| Tier colors | See spec 15 | Red=Scarce, Orange=Low, White=Normal, LightBlue=Abundant, Blue=Surplus |

## 11. Dependencies

| Dependency | Direction | Nature |
|---|---|---|
| `economy_manager.gd` | Data source | `goods_catalog`, `cargo`, `player_gold`, `can_buy()`, `can_sell()`, `buy_good()`, `sell_good()` |
| `port_economy.gd` | Data source | `stocks`, `calculate_price()`, `get_price_tier()`, `get_trend()` |
| `trade_good.gd` | Data source | `good_name` for display |
| `game_events.gd` | Bus | `player_docked`, `player_departed`, `price_updated`, `cargo_changed` |
| Godot `CanvasLayer` | Engine | Base class for UI layering |
| Godot `Input` | Engine | `Input.is_key_pressed(KEY_SHIFT)` for bulk trades |
| `cargo_panel.gd` | Companion | Hides when market opens, shows when market closes |

## 12. Known Limitations and Future Work

| Limitation | Impact | Future Direction |
|---|---|---|
| Cargo bar max uses `CARGO_CAPACITY` constant (120) | Incorrect for non-default ships (Sloop=80, Frigate=200) | Use `EconomyManager.get_cargo_capacity()` for bar max and label |
| No quantity input field | Player must click repeatedly or Shift-click in batches of 5 | Add numeric input or slider for precise quantities |
| `_update_all_rows()` called 3x per trade | Redundant work | Deduplicate by deferring to next frame |
| No tooltip on goods | Description text in TradeGood goes unused | Add hover tooltip showing `trade_good.description` and weight |
| No profit/loss indicator | Player cannot see if a trade is profitable | Show buy price vs. last buy price, or estimated profit |
| UI built entirely in code | Hard to iterate on layout | Convert to `.tscn` scene file for visual editing |
| No sound effects | Trading feels silent | Add buy/sell audio cues |
| No animation | Panel appears/disappears instantly | Add fade-in/fade-out or slide transition |
| No keyboard navigation | Mouse-only for row selection | Add arrow key navigation, Enter to buy, Backspace to sell |
| Alphabetical sort only | May not match player preference | Add sortable columns (by price, by stock, by held) |
| CargoPanel position hardcoded | May overlap with other HUD elements | Make position configurable or responsive |
| No "sell all" button | Tedious to empty cargo | Add per-good "sell all" and global "sell all" buttons |
