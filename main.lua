-- RollEverything
-- Extends the vanilla shop reroll so Jokers, Vouchers, and visible Booster Packs
-- are refreshed by the same button and at the same reroll cost.
--
-- Voucher stock is stored using Steamodded's array + spawn-map format. The
-- one-at-a-time helper below is adapted from the reference Voucher-restock mod
-- so bought and unbought slots can be handled without corrupting that state.

local function snapshot_cards(area)
    local cards = {}
    if not area or not area.cards then
        return cards
    end

    for _, card in ipairs(area.cards) do
        cards[#cards + 1] = card
    end

    return cards
end

local function configured_voucher_slots()
    local game = G and G.GAME
    if not game then return 1 end

    local params = game.starting_params or {}
    local modifiers = game.modifiers or {}
    local base_slots = tonumber(params.vouchers_in_shop) or 1
    local extra_slots = tonumber(modifiers.extra_vouchers) or 0

    return math.max(1, base_slots + extra_slots)
end

local function ensure_smods_voucher_state()
    if not (G and G.GAME and G.GAME.current_round
        and SMODS and type(SMODS.get_next_vouchers) == 'function') then
        return
    end

    local voucher_state = G.GAME.current_round.voucher
    if type(voucher_state) ~= 'table' or type(voucher_state.spawn) ~= 'table' then
        -- v0.1.1 could save a single Voucher key where Steamodded expects
        -- { [1] = key, spawn = { [key] = true } }. Repair affected saves before
        -- Steamodded's shop patch iterates voucher_state.spawn.
        local ok, repaired_state = pcall(SMODS.get_next_vouchers)
        if not ok or type(repaired_state) ~= 'table' then
            repaired_state = { spawn = {} }
            print('[RollEverything] Could not regenerate the saved Voucher state; created an empty safe state.')
        end
        repaired_state.spawn = type(repaired_state.spawn) == 'table' and repaired_state.spawn or {}
        G.GAME.current_round.voucher = repaired_state
        print('[RollEverything] Repaired an invalid saved Steamodded Voucher state.')
    end
end

-- Repair an affected save before vanilla/Steamodded builds the shop UI.
if Game and type(Game.update_shop) == 'function' then
    local vanilla_update_shop = Game.update_shop
    function Game:update_shop(dt)
        ensure_smods_voucher_state()
        return vanilla_update_shop(self, dt)
    end
end

local function can_roll_voucher(dest)
    if type(get_current_pool) ~= 'function' then return false end

    local ok, pool = pcall(get_current_pool, 'Voucher')
    if not ok or type(pool) ~= 'table' then return false end

    for _, key in ipairs(pool) do
        if key ~= 'UNAVAILABLE' and not (dest.spawn and dest.spawn[key]) then
            return true
        end
    end

    return false
end

-- Append exactly one new ante Voucher to dest. Temporarily limiting the helper
-- to one open slot prevents it from filling beyond the number we still need.
local function roll_one_voucher_into(dest)
    if not (SMODS and type(SMODS.get_next_vouchers) == 'function') then
        return nil
    end

    dest.spawn = type(dest.spawn) == 'table' and dest.spawn or {}
    if not can_roll_voucher(dest) then return nil end

    local game = G.GAME
    local params = game and game.starting_params
    if type(params) ~= 'table' then return nil end

    local modifiers = game.modifiers
    local old_slots = params.vouchers_in_shop
    local old_extra = modifiers and modifiers.extra_vouchers
    local before = #dest

    params.vouchers_in_shop = before + 1
    if modifiers then modifiers.extra_vouchers = 0 end

    local ok, err = pcall(SMODS.get_next_vouchers, dest)

    -- Restore global run settings even when Steamodded's helper errors.
    params.vouchers_in_shop = old_slots
    if modifiers then modifiers.extra_vouchers = old_extra end

    if not ok then
        if type(sendErrorMessage) == 'function' then
            sendErrorMessage(tostring(err), 'RollEverything')
        else
            print('[RollEverything] Voucher generation failed: ' .. tostring(err))
        end
        return nil
    end

    if #dest <= before then return nil end

    local key = dest[#dest]
    -- Keep our state safe even if a helper implementation appends without
    -- marking the key in the spawn lookup.
    dest.spawn[key] = true
    return key
end

local function copy_unbought_voucher_state()
    ensure_smods_voucher_state()

    local source = G.GAME.current_round and G.GAME.current_round.voucher or {}
    local kept = { spawn = {} }
    local bought = 0

    if type(source) == 'table' then
        for _, key in ipairs(source) do
            if source.spawn and source.spawn[key] then
                kept[#kept + 1] = key
                kept.spawn[key] = true
            else
                -- Steamodded clears the spawn flag for a redeemed Voucher.
                bought = bought + 1
            end
        end
    end

    return kept, bought
end

-- Restock only purchased ante Voucher slots for the next shop. Unbought
-- Vouchers remain in the state and are not duplicated or replaced.
local function restock_bought_voucher_slots()
    local kept, bought = copy_unbought_voucher_state()
    local room = math.max(0, configured_voucher_slots() - #kept)
    local needed = math.min(bought, room)

    for _ = 1, needed do
        if not roll_one_voucher_into(kept) then break end
    end

    G.GAME.current_round.voucher = kept
end

-- Detect purchases so the next shop can replace only the consumed Voucher slot.
local redeem_ref = Card and Card.redeem
if type(redeem_ref) == 'function' then
    function Card:redeem()
        local bought_shop_voucher = self.ability
            and self.ability.set == 'Voucher'
            and self.shop_voucher

        redeem_ref(self)

        if bought_shop_voucher and G.GAME then
            G.GAME.roll_everything_voucher_restock = true
        end
    end
end

-- Run after the vanilla end_round work has queued its own events, and before
-- the next shop is built. A boss transition already advances the Voucher tier.
local end_round_ref = end_round
if type(end_round_ref) == 'function' then
    function end_round()
        end_round_ref()

        if not (G and G.E_MANAGER and type(Event) == 'function') then return end

        G.E_MANAGER:add_event(Event({
            trigger = 'immediate',
            blocking = false,
            func = function()
                if not G.GAME or G.STATE == G.STATES.GAME_OVER then
                    return true
                end

                local is_boss = G.GAME.blind
                    and G.GAME.blind.get_type
                    and G.GAME.blind:get_type() == 'Boss'

                if is_boss then
                    G.GAME.roll_everything_voucher_restock = nil
                    return true
                end

                if not G.GAME.roll_everything_voucher_restock then
                    return true
                end

                G.GAME.roll_everything_voucher_restock = nil
                restock_bought_voucher_slots()
                return true
            end
        }))
    end
end

local function reroll_shop_vouchers()
    local area = G.shop_vouchers
    if not area or not area.cards or not area.T then
        return false
    end

    if not (SMODS
        and type(SMODS.get_next_vouchers) == 'function'
        and type(SMODS.add_voucher_to_shop) == 'function') then
        print('[RollEverything] Steamodded Voucher helpers are unavailable; Voucher reroll was skipped safely.')
        return false
    end

    local old_cards = snapshot_cards(area)
    local old_card_limit = (area.config and area.config.card_limit) or #old_cards
    local ante_slots = configured_voucher_slots()

    -- Voucher Tag adds physical slots outside the ante Voucher state. Preserve
    -- those slots separately so they do not pollute Steamodded's saved array.
    local desired_slots = math.max(ante_slots, old_card_limit, #old_cards)
    local extra_tag_slots = math.max(0, desired_slots - ante_slots)

    -- Seed the temporary spawn map with the old visible stock. That prevents
    -- a newly rolled Voucher from being identical to one it is replacing.
    local selection_state = { spawn = {} }
    for _, old_card in ipairs(old_cards) do
        local key = old_card.config and old_card.config.center_key
        if key then selection_state.spawn[key] = true end
    end

    -- Use the reference mod's one-at-a-time generation strategy. The helper
    -- stops cleanly when the available Voucher pool is exhausted.
    for _ = 1, ante_slots do
        if not roll_one_voucher_into(selection_state) then break end
    end

    -- The temporary state also contains excluded old keys. Strip those from
    -- the saved state, retaining only the newly selected array entries.
    local new_voucher_state = { spawn = {} }
    for _, key in ipairs(selection_state) do
        new_voucher_state[#new_voucher_state + 1] = key
        new_voucher_state.spawn[key] = true
    end

    -- Select Voucher Tag extras independently and avoid duplicating any new
    -- ante Voucher selected above.
    local tag_voucher_keys = {}
    if extra_tag_slots > 0 and type(get_next_voucher_key) == 'function' then
        G.ARGS = G.ARGS or {}
        local previous_tag_pool = G.ARGS.voucher_tag
        G.ARGS.voucher_tag = {}

        for _, key in ipairs(new_voucher_state) do
            G.ARGS.voucher_tag[key] = true
        end

        for _ = 1, extra_tag_slots do
            local key = get_next_voucher_key(true)
            if key and key ~= 'UNAVAILABLE' and G.P_CENTERS[key] then
                tag_voucher_keys[#tag_voucher_keys + 1] = key
                G.ARGS.voucher_tag[key] = true
            end
        end

        G.ARGS.voucher_tag = previous_tag_pool
    end

    -- Select all replacements first; only then remove the previous cards.
    for _, old_card in ipairs(old_cards) do
        local removed_card = area:remove_card(old_card)
        if removed_card then
            removed_card:remove()
        end
    end

    -- Keep Steamodded's array + spawn state intact for redemption, save/load,
    -- future shop construction, and compatibility with other mods.
    G.GAME.current_round.voucher = new_voucher_state

    for _, key in ipairs(new_voucher_state) do
        if new_voucher_state.spawn[key] and G.P_CENTERS[key] then
            SMODS.add_voucher_to_shop(key, true)
        end
    end

    -- Voucher Tag cards are not part of current_round.voucher.
    for _, key in ipairs(tag_voucher_keys) do
        local card = Card(
            area.T.x + area.T.w / 2,
            area.T.y,
            G.CARD_W,
            G.CARD_H,
            G.P_CARDS.empty,
            G.P_CENTERS[key],
            {
                bypass_discovery_center = true,
                bypass_discovery_ui = true
            }
        )

        card.from_tag = true
        create_shop_card_ui(card, 'Voucher', area)
        card:start_materialize()
        area:emplace(card)
    end

    area.config.card_limit = math.max(desired_slots, #area.cards)

    -- This reroll has now refreshed the purchased slot too; do not restock it
    -- a second time when the next shop is generated.
    G.GAME.roll_everything_voucher_restock = nil
    return true
end

local function reroll_shop_boosters()
    local area = G.shop_booster
    if not area or not area.cards or not area.T then
        return
    end

    local used_packs = G.GAME.current_round.used_packs or {}
    G.GAME.current_round.used_packs = used_packs

    -- Generate replacements for both shop positions, including positions
    -- marked 'USED' because a Booster Pack was purchased before this reroll.
    local replacement_keys = {}
    for pack_position = 1, 2 do
        local pack_center = get_pack('shop_pack')
        if pack_center and pack_center.key and G.P_CENTERS[pack_center.key] then
            replacement_keys[pack_position] = pack_center.key
        else
            local previous_key = used_packs[pack_position]
            if previous_key and previous_key ~= 'USED' and G.P_CENTERS[previous_key] then
                replacement_keys[pack_position] = previous_key
            end
        end
    end

    -- Remove all currently visible packs before rebuilding both positions.
    local old_cards = snapshot_cards(area)
    for _, old_card in ipairs(old_cards) do
        local removed_card = area:remove_card(old_card)
        if removed_card then
            removed_card:remove()
        end
    end

    for pack_position = 1, 2 do
        local pack_key = replacement_keys[pack_position]
        if pack_key and G.P_CENTERS[pack_key] then
            local new_card = Card(
                area.T.x + area.T.w / 2,
                area.T.y,
                G.CARD_W * 1.27,
                G.CARD_H * 1.27,
                G.P_CARDS.empty,
                G.P_CENTERS[pack_key],
                {
                    bypass_discovery_center = true,
                    bypass_discovery_ui = true
                }
            )

            create_shop_card_ui(new_card, 'Booster', area)
            new_card.ability.booster_pos = pack_position
            new_card:start_materialize()
            area:emplace(new_card)

            -- Reset the position to its fresh stock key so opening the new
            -- pack marks this newly generated slot as USED again.
            used_packs[pack_position] = pack_key
        end
    end
end

-- Use the existing button so vanilla handles payment, free rerolls, reroll
-- statistics, sounds, and Joker callbacks exactly as usual.
local vanilla_reroll_shop = G.FUNCS.reroll_shop

if type(vanilla_reroll_shop) == 'function' then
    G.FUNCS.reroll_shop = function(e)
        local result = vanilla_reroll_shop(e)

        -- The vanilla handler queues the Joker replacement in the event
        -- manager. Refreshing these areas here leaves that behavior untouched.
        if G.GAME and G.GAME.current_round then
            reroll_shop_vouchers()
            reroll_shop_boosters()
        end

        return result
    end
else
    print('[RollEverything] Could not find G.FUNCS.reroll_shop; the full-shop reroll hook was not installed.')
end
