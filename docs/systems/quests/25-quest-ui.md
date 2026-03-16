# 25 — Quest UI (QuestJournal)

## 1. Purpose and Design Intent

QuestJournal is the CanvasLayer that provides all quest-related user interface: the quest offer panel shown when docking at ports with available quests, the quest journal toggled with the J key, completion/objective notifications, and the persistent gold display. It is a purely read-only consumer of game state — it never modifies quest states, reputation, or gold directly. All interactions flow through QuestManager's public API.

Design principles:

- **UI reads state, never owns it.** QuestJournal calls `QuestManager.accept_quest()` when the player presses Accept, but does not track quest state itself.
- **Signal-driven updates.** The journal refreshes in response to signals, not on every frame. `_process` only handles notification fade timing.
- **Built programmatically.** All controls are created in `_ready()` using Godot's default theme. No `.tscn` scene file is required.
- **Layered rendering.** The CanvasLayer sits at layer 10 (above the HUD), with the journal panel at z_index 25, the notification at z_index 30, and the offer panel at z_index 20.

## 2. Source Files

| File | Role |
|---|---|
| `scenes/ui/quest_journal.gd` | All UI logic — offer panel, journal panel, notification, gold display. |
| `systems/quests/quest_manager.gd` | Data source — QuestJournal reads definitions, states, and progress via public API. |
| `systems/quests/faction_manager.gd` | Data source — reputation values and tier names for faction display. |
| `systems/quests/faction.gd` | `Faction` resource — provides `display_name` and tier color logic. |

## 3. State Variables

| Name | Type | Range / Domain | Default | Description |
|---|---|---|---|---|
| `_offer_panel` | `PanelContainer` | Godot node | created in `_ready()` | The centered quest offer popup. Visible when a quest is available at the docked port. |
| `_offer_title` | `Label` | — | — | Quest title in the offer panel. Font size 22. |
| `_offer_desc` | `Label` | — | — | Quest description. Autowrapped. Font size 15. Min width 380px. |
| `_offer_rewards` | `Label` | — | — | Reward summary text. Green color (0.4, 0.8, 0.4). Font size 14. |
| `_offer_faction_label` | `Label` | — | — | Faction name display. Grey-blue color (0.6, 0.6, 0.7). Font size 13. |
| `_offer_accept_btn` | `Button` | — | — | "Accept" button. 120x36px. Calls `_on_accept_pressed()`. |
| `_offer_close_btn` | `Button` | — | — | "Decline" button. 120x36px. Calls `_on_decline_pressed()`. |
| `_pending_offers` | `Array[String]` | quest_ids | `[]` | Queue of quest IDs waiting to be offered. When one offer is dismissed, the next is shown. |
| `_current_offer` | `String` | quest_id or `""` | `""` | The quest_id currently displayed in the offer panel. |
| `_journal_panel` | `PanelContainer` | Godot node | created in `_ready()` | The quest journal popup. Toggled with J key. |
| `_journal_visible` | `bool` | true/false | `false` | Whether the journal panel is currently shown. |
| `_active_list` | `VBoxContainer` | — | — | Container for active quest entries in the journal. |
| `_completed_list` | `VBoxContainer` | — | — | Container for completed quest entries in the journal. |
| `_faction_list` | `VBoxContainer` | — | — | Container for faction reputation entries in the journal. |
| `_notify_label` | `Label` | — | — | Centered notification banner for quest/objective completion. |
| `_notify_timer` | `float` | >= 0.0 | `0.0` | Countdown timer for notification visibility. |
| `_gold_label` | `Label` | — | — | Persistent gold display in top-right corner. |

## 4. Constants and Magic Numbers

| Name | Value | Unit | Rationale |
|---|---|---|---|
| `NOTIFY_DURATION` | `3.0` | seconds | How long the notification banner stays visible before fading. |
| CanvasLayer `layer` | `10` | render layer | Above the HUD (default layer 0) so quest UI is always on top. |
| Offer panel `custom_minimum_size` | `420 x 280` | pixels | Sized to fit a quest title, description paragraph, rewards, and two buttons without scrolling. |
| Offer panel `z_index` | `20` | z-order | Below the journal (25) and notification (30), but above game elements. |
| Journal panel `custom_minimum_size` | `500 x 500` | pixels | Large enough to show several active quests with objectives and a faction section. |
| Journal panel `z_index` | `25` | z-order | Above the offer panel so it can overlay it. |
| Notification `z_index` | `30` | z-order | Highest z-order — always visible above all other quest UI. |
| Notification `position` | `(0, 80)` | pixels | Offset from top-center. Below the top edge to avoid overlap with OS title bar. |
| Notification `size` | `1280 x 40` | pixels | Full viewport width for centered text. |
| Notification font size | `20` | points | Large enough to be readable as a transient notification. |
| Notification color | `(1.0, 0.9, 0.3)` | RGBA | Gold/yellow color to indicate achievement. |
| Gold label `position` | `(1100, 16)` | pixels | Top-right area. Assumes 1280px viewport width. |
| Gold label `size` | `160 x 30` | pixels | Wide enough for "Gold: 99999". |
| Gold label font size | `16` | points | Smaller than notification but always visible. |
| Gold label color | `(1.0, 0.85, 0.2)` | RGBA | Gold color matching the game's currency theme. |

### UI Color Scheme

| Element | Color (R, G, B) | Usage |
|---|---|---|
| Offer header "QUEST AVAILABLE" | (0.8, 0.7, 0.3) | Warm gold, draws attention. |
| Offer faction label | (0.6, 0.6, 0.7) | Subdued grey-blue, secondary info. |
| Offer rewards text | (0.4, 0.8, 0.4) | Green, positive/rewarding. |
| Active quest header | (0.9, 0.8, 0.3) | Gold, important/active. |
| Active quest title | (1.0, 0.95, 0.8) | Warm white, primary text. |
| Active quest description | (0.7, 0.7, 0.7) | Grey, secondary text. |
| Objective incomplete | (0.9, 0.85, 0.6) | Warm yellow, in-progress. |
| Objective complete | (0.4, 0.9, 0.4) | Bright green, done. |
| Completed quest header | (0.4, 0.8, 0.4) | Green, achievement. |
| Completed quest entry | (0.3, 0.6, 0.3) | Dark green, historical. |
| Faction header | (0.5, 0.7, 1.0) | Blue, informational. |
| Faction hostile/unfriendly (tier 0-1) | (0.9, 0.3, 0.3) | Red, danger. |
| Faction wary (tier 2) | (0.9, 0.6, 0.3) | Orange, caution. |
| Faction neutral (tier 3) | (0.7, 0.7, 0.7) | Grey, baseline. |
| Faction acquainted/friendly (tier 4-5) | (0.4, 0.8, 0.4) | Green, positive. |
| Faction trusted/allied (tier 6-7) | (0.4, 0.7, 1.0) | Blue, strong alliance. |
| Empty list placeholder | (0.5, 0.5, 0.5) | Grey, unobtrusive. |

## 5. Formulas and Algorithms

### 5.1 Quest Offer Flow

```
When player docks at port:
  1. QuestManager emits quest_available(quest_id, port_id) for each available quest.
  2. QuestJournal._on_quest_available(quest_id, port_id):
     - If offer panel already visible:
         Append quest_id to _pending_offers queue.
     - Else:
         Call _show_offer(quest_id) immediately.

_show_offer(quest_id):
  1. Fetch QuestDefinition from QuestManager.
  2. Set _current_offer = quest_id.
  3. Populate title, description, faction label, rewards text.
  4. Set _offer_panel.visible = true.

When player clicks Accept:
  1. Call QuestManager.accept_quest(_current_offer).
  2. Call _dismiss_offer() which hides panel and calls _show_next_offer().

When player clicks Decline:
  1. Call _dismiss_offer() which hides panel and calls _show_next_offer().

_show_next_offer():
  while _pending_offers not empty:
    Pop front.
    If quest still AVAILABLE (not accepted between queue and display):
      _show_offer(popped_id).
      return.
  // No more offers.
```

**Worked example:** Player docks at a port with 3 available quests (A, B, C).

1. `quest_available(A)` fires. Offer panel not visible. `_show_offer(A)`.
2. `quest_available(B)` fires. Panel visible. `_pending_offers = [B]`.
3. `quest_available(C)` fires. Panel visible. `_pending_offers = [B, C]`.
4. Player clicks Accept on A. `accept_quest(A)` called. `_dismiss_offer()` -> `_show_next_offer()`:
   - Pop B. B is still AVAILABLE. `_show_offer(B)`.
5. Player clicks Decline on B. `_dismiss_offer()` -> `_show_next_offer()`:
   - Pop C. C is still AVAILABLE. `_show_offer(C)`.
6. Player clicks Decline on C. `_dismiss_offer()` -> `_show_next_offer()`:
   - Queue empty. Panel stays hidden.

### 5.2 Notification Fade

```
_show_notification(text):
  _notify_label.text = text
  _notify_label.visible = true
  _notify_label.modulate.a = 1.0
  _notify_timer = NOTIFY_DURATION  (3.0)

_process(delta):
  if _notify_timer > 0.0:
    _notify_timer -= delta
    if _notify_timer <= 0.0:
      _notify_label.visible = false    # completely hidden after 3s
    elif _notify_timer < 1.0:
      _notify_label.modulate.a = _notify_timer   # fade during last second
```

**Worked example:** Notification shown at t=0.

| Time (s) | `_notify_timer` | `modulate.a` | Visible |
|---|---|---|---|
| 0.0 | 3.0 | 1.0 | Yes |
| 1.0 | 2.0 | 1.0 | Yes (fully opaque, timer > 1.0) |
| 2.0 | 1.0 | 1.0 | Yes (timer == 1.0, `< 1.0` is false) |
| 2.2 | 0.8 | 0.8 | Yes (fading) |
| 2.5 | 0.5 | 0.5 | Yes (half transparent) |
| 2.8 | 0.2 | 0.2 | Yes (mostly transparent) |
| 3.0 | 0.0 | — | No (hidden) |

The notification is fully opaque for the first 2 seconds, then linearly fades over the final 1 second.

### 5.3 Journal Refresh

```
_toggle_journal():
  _journal_visible = !_journal_visible
  _journal_panel.visible = _journal_visible
  if _journal_visible:
    _refresh_journal()

_refresh_journal():
  1. Clear all children from _active_list, _completed_list, _faction_list.
  2. For each active quest:
       Add VBoxContainer with:
         - Title label (font 16, warm white)
         - Description label (font 13, grey, autowrap, min-width 420)
         - For each objective:
             Progress text: "> description (current/required)"
             Color: green if complete, warm yellow if incomplete
  3. For each completed quest:
       Add Label with title (font 14, dark green)
  4. For each faction:
       Add Label with "DisplayName: TierName (value)"
       Color based on tier (red/orange/grey/green/blue)
  5. If any list is empty, show placeholder text.
```

### 5.4 Reward Text Construction

```
_show_offer(quest_id):
  reward_parts = []
  if gold_reward > 0:
    append "%d gold" % gold_reward
  for faction_id in reputation_rewards:
    lookup display_name from FactionManager
    append "+%d %s reputation" % [amount, display_name]
  _offer_rewards.text = "Rewards: " + ", ".join(reward_parts)
```

**Example output:** `"Rewards: 200 gold, +15 Spain reputation"`

### 5.5 Gold Display Update

```
_update_gold_display():
  econ = get_node_or_null("/root/EconomyManager")
  if econ:
    text = "Gold: %d" % econ.player_gold
  else:
    text = "Gold: ---"
```

Updated on: `quest_accepted`, `quest_completed`, and `gold_changed` signals.

## 6. Signal Contract

### Signals Subscribed

| Signal | Handler | UI Reaction |
|---|---|---|
| `quest_available(quest_id, port_id)` | `_on_quest_available` | Shows offer panel or queues the quest_id. |
| `quest_accepted(quest_id)` | `_on_quest_accepted` | Updates gold display. Refreshes journal if visible. |
| `quest_completed(quest_id)` | `_on_quest_completed` | Shows notification: `"Quest Complete: <title> (+<gold> gold)"`. Updates gold display. Refreshes journal if visible. |
| `quest_objective_completed(quest_id, objective_id)` | `_on_quest_objective_completed` | Shows notification: `"Objective Complete: <description>"`. |
| `reputation_changed(faction_id, old_tier, new_tier)` | `_on_reputation_changed` | Shows notification: `"<DisplayName> standing: <TierName>"`. Refreshes journal if visible. |
| `player_departed(port_id)` | `_on_player_departed` | Hides offer panel, clears current offer and pending queue. |
| `gold_changed(new_amount)` | `_on_gold_changed` | Updates the persistent gold display via `_update_gold_display()`. |

### Signals Emitted

None. QuestJournal is a pure consumer.

## 7. State Machines and Transitions

### Offer Panel State

```
   [Hidden]
      │
      │ quest_available signal (no panel showing)
      v
   [Showing Offer]  <──── _show_next_offer (pending queue not empty)
      │         │
      │ Accept  │ Decline / Escape / player_departed
      v         v
   [Hidden] ────> [Showing Next Offer] (if pending queue not empty)
      ^                    │
      │                    │ Accept / Decline / Escape
      └────────────────────┘
```

### Journal Panel State

```
   [Hidden]  <──── J key / Escape
      │
      │ J key
      v
   [Visible] ──── J key / Escape ──> [Hidden]
      │
      │ (refreshed on toggle-open, quest_accepted, quest_completed)
```

### Notification State

```
   [Hidden]
      │
      │ _show_notification()
      v
   [Visible, Full Opacity]  (timer = 3.0, modulate.a = 1.0)
      │
      │ timer counts down (2.0s at full opacity)
      v
   [Visible, Fading]  (timer < 1.0, modulate.a = timer)
      │
      │ timer reaches 0
      v
   [Hidden]
```

## 8. Edge Cases and Boundary Behavior

| Scenario | Behavior |
|---|---|
| Quest available signal fires while offer panel already showing | Quest ID added to `_pending_offers` queue. Shown when current offer is dismissed. |
| Player departs port while offer panel is showing | `_on_player_departed` hides panel, clears `_current_offer` and `_pending_offers`. No crash. |
| Player presses Escape while offer panel showing | Calls `_dismiss_offer()`. Hides panel and shows next pending if any. |
| Player presses Escape while journal showing | Toggles journal closed. |
| Player presses Escape with neither panel showing | Event not consumed (falls through to other handlers). |
| Player presses J while offer panel showing | Journal toggles over the offer panel (z_index 25 > 20). Both visible simultaneously. |
| Multiple notifications in quick succession | Each `_show_notification()` call overwrites the previous text and resets the timer. Only the latest notification is visible. |
| QuestManager is null | `_get_quest_manager()` returns null. All methods that use it return early. No crash, but no content displayed. |
| FactionManager is null | Faction display names fall back to `faction_id.capitalize()`. Faction section in journal is empty. |
| EconomyManager is null | Gold display shows "Gold: ---". |
| Quest with no objectives | Active quest entry shows title and description but no objective lines. |
| Quest with no rewards | Rewards text shows "Rewards: " with empty string after it. |
| Pending offer queue contains quest that was accepted between queue time and display time | `_show_next_offer()` checks `quest_mgr.get_state(next_id) == QuestState.AVAILABLE`. If already accepted, skips to next in queue. |
| Viewport width differs from assumed 1280px | Gold label at position (1100, 16) may not be in the top-right corner. Notification size (1280, 40) may not span full width. Layout is not responsive. |

## 9. Data Format

### Offer Panel Content (Runtime)

```
┌─────────────────────────────────────────┐
│           QUEST AVAILABLE               │ (font 14, gold)
│        The Governor's Cargo             │ (font 22, white)
│ ─────────────────────────────────────── │
│ Faction: Spain                          │ (font 13, grey-blue)
│ The governor of San Miguel needs rum    │ (font 15, white, autowrap)
│ delivered to Port Royal for an          │
│ upcoming celebration...                 │
│                                         │
│ Rewards: 200 gold, +15 Spain reputation │ (font 14, green)
│                                         │
│       [ Accept ]    [ Decline ]         │ (120x36 each, 16px gap)
└─────────────────────────────────────────┘
  420px x 280px minimum, centered, z_index=20
```

### Journal Panel Content (Runtime)

```
┌──────────────────────────────────────────────────┐
│                QUEST JOURNAL                      │ (font 22, white)
│    Press J to close  |  F2 to add debug cargo     │ (font 12, grey)
│ ──────────────────────────────────────────────── │
│ Active Quests                                     │ (font 18, gold)
│ The Governor's Cargo                              │ (font 16, warm white)
│ The governor of San Miguel needs rum...           │ (font 13, grey, autowrap)
│   > Deliver 5 barrels of Rum to Port Royal (2/5)  │ (font 14, warm yellow)
│                                                    │
│ Charting Unknown Waters                            │ (font 16, warm white)
│ The Spanish cartographer in Havana...              │ (font 13, grey)
│   > Discover 3 new ports (1/3)                     │ (font 14, warm yellow)
│ ──────────────────────────────────────────────── │
│ Completed Quests                                   │ (font 18, green)
│ Smuggler's Run                                     │ (font 14, dark green)
│ ──────────────────────────────────────────────── │
│ Faction Standing                                   │ (font 18, blue)
│ Spain: Neutral (15)                                │ (font 14, grey)
│ England: Neutral (-8)                              │ (font 14, grey)
│ Netherlands: Neutral (0)                           │ (font 14, grey)
│ Pirates: Neutral (-8)                              │ (font 14, grey)
└──────────────────────────────────────────────────┘
  500px x 500px minimum, centered, scrollable, z_index=25
```

### Notification Display

```
                Quest Complete: The Governor's Cargo (+200 gold)
                                 ↑
                   (font 20, gold color, centered at top, z_index=30)
                   (visible 3s total, fades over last 1s)
```

## 10. Configuration and Tuning Guide

| What to tune | Where | Impact |
|---|---|---|
| Notification duration | `NOTIFY_DURATION` constant | Increase for slower readers. Decrease for less intrusive notifications. |
| Notification fade time | Hardcoded `< 1.0` check in `_process()` | Change the threshold to adjust fade duration. E.g., `< 1.5` for 1.5s fade. |
| Offer panel size | `custom_minimum_size` in `_create_offer_panel()` | Increase for longer quest descriptions. Decrease for less screen obstruction. |
| Journal panel size | `custom_minimum_size` in `_create_journal_panel()` | Affects how many entries are visible without scrolling. |
| Toggle key | `KEY_J` check in `_unhandled_input()` | Change to any other key. Consider input map integration for remapping. |
| Gold label position | `_gold_label.position` in `_create_gold_display()` | Currently hardcoded to (1100, 16). Should be anchored to viewport for responsive layout. |
| Z-index layering | Individual `z_index` assignments | Offer=20, Journal=25, Notification=30. Adjust to change overlap priority. |
| Color scheme | Individual `add_theme_color_override()` calls | All colors are hardcoded in the source. A theme resource would be more maintainable. |

## 11. Dependencies

| Dependency | Direction | Purpose |
|---|---|---|
| `QuestManager` (autoload) | Read | `get_definition()`, `get_state()`, `get_progress()`, `get_active_quests()`, `get_completed_quests()`, `accept_quest()`, `get_objective_progress_text()`. |
| `FactionManager` (autoload) | Read | `get_faction()`, `get_all_faction_ids()`, `get_reputation()`, `get_tier()`, `get_tier_name_for()`. |
| `EconomyManager` (autoload) | Read | `player_gold` for gold display. |
| `GameEvents` (autoload) | Subscribe | All 7 signals listed in Signal Contract. |
| `QuestDefinition` (Resource) | Read | Typed access to quest data fields. |
| `Faction` (Resource) | Read | `display_name`, `get_tier_name()` for display. |

## 12. Known Limitations and Future Work

- **Not responsive.** Layout uses hardcoded pixel positions and sizes. Does not adapt to different viewport resolutions or aspect ratios. Gold label assumes 1280px viewport width.
- **No scene file.** Entire UI is built programmatically in `_ready()`. Migrating to a `.tscn` file would improve visual iteration and theming.
- **No theme resource.** Colors and font sizes are hardcoded as overrides. A Godot Theme resource would centralize styling.
- **Single notification channel.** Rapid-fire events overwrite previous notifications. A queue or stacking system would prevent missed messages.
- **No quest details view.** Active quest entries in the journal show title, description, and objectives but no rewards, prerequisites, or narrative context.
- **No quest tracking/waypoints.** There is no minimap marker or compass indicator for quest destinations.
- **No abandoned/failed quest display.** The journal shows active and completed quests but has no section for failed or abandoned quests.
- **No scrollbar styling.** The ScrollContainer uses Godot's default scrollbar. Custom styling would match the game's visual identity.
- **Keyboard-only offer interaction.** Accept/Decline buttons work with mouse clicks but there are no keyboard shortcuts (e.g., Enter to accept, Escape to decline — Escape does work for decline).
- **Debug hint visible in release.** The "F2 to add debug cargo" text in the journal hint should be removed or hidden in release builds.
