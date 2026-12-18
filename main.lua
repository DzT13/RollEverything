-- RollEverything
-- Extends the vanilla shop reroll so Jokers, Vouchers, and visible Booster Packs
-- are refreshed by the same button and at the same reroll cost.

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

local function ensure_smods_voucher_state()
    if not (G and G.GAME and G.GAME.current_round
        and SMODS and type(SMODS.get_next_vouchers) == 'function') then
        return
    end

    local voucher_state = G.GAME.current_round.voucher
    if type(voucher_state) ~= 'table' or type(voucher_state.spawn) ~= 'table' then
        -- v0.1.1 could save a single Voucher key where Steamodded expects
        -- { [1] = key, spawn = { [key] = true } }. Repair old run saves before
        -- Steamodded's shop patch calls pairs(voucher_state.spawn).
        G.GAME.current_round.voucher = SMODS.get_next_vouchers()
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

local function reroll_shop_vouchers()
    local area = G.shop_vouchers
    if not area or not area.cards or not area.T then
        return
    end

    local old_cards = snapshot_cards(area)
    local old_card_limit = (area.config and area.config.card_limit) or #old_cards

    -- Steamodded stores Voucher stock as an array plus a .spawn lookup table.
    -- Never replace that state with a single string key: the SMODS shop patch
    -- iterates G.GAME.current_round.voucher.spawn when the next shop is built.
    if SMODS
        and type(SMODS.get_next_vouchers) == 'function'
        and type(SMODS.add_voucher_to_shop) == 'function' then

        local configured_slots = (G.GAME.starting_params and G.GAME.starting_params.vouchers_in_shop) or 1
        configured_slots = configured_slots + ((G.GAME.modifiers and G.GAME.modifiers.extra_vouchers) or 0)

        -- Voucher Tag adds a physical slot to the area. card_limit remains
        -- increased after the tagged Voucher is purchased, so retain that slot.
        local desired_slots = math.max(configured_slots, old_card_limit, #old_cards)
        local extra_tag_slots = math.max(0, desired_slots - configured_slots)

        -- Keep the old cards in the area while selecting replacements so the
        -- vanilla pool excludes the stock that is about to be rerolled.
        local new_voucher_state = SMODS.get_next_vouchers({spawn = {}})
        if type(new_voucher_state) ~= 'table' then
            print('[RollEverything] SMODS.get_next_vouchers did not return a Voucher state table.')
            return
        end
        new_voucher_state.spawn = new_voucher_state.spawn or {}

        -- Select Voucher Tag extras through the tag pool and record them
        -- separately from the ante Voucher list managed by Steamodded.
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

        -- Remove the previous cards only after all replacement keys have
        -- been selected.
        for _, old_card in ipairs(old_cards) do
            local removed_card = area:remove_card(old_card)
            if removed_card then
                removed_card:remove()
            end
        end

        -- Keep Steamodded's expected table state intact for shop loading,
        -- voucher redemption, save/load, and other mods.
        G.GAME.current_round.voucher = new_voucher_state

        for _, key in ipairs(new_voucher_state) do
            if new_voucher_state.spawn[key] and G.P_CENTERS[key] then
                SMODS.add_voucher_to_shop(key, true)
            end
        end

        -- Rebuild any extra Voucher Tag slots without treating them as the
        -- ante Voucher entries in Steamodded's voucher state.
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
        return
    end

    -- Vanilla fallback for environments without Steamodded's Voucher helpers.
    local extra_voucher_count = 0
    for _, old_card in ipairs(old_cards) do
        if not old_card.shop_voucher then
            extra_voucher_count = extra_voucher_count + 1
        end
    end

    local function select_tag_vouchers(count)
        local keys = {}
        G.ARGS = G.ARGS or {}
        local previous_tag_pool = G.ARGS.voucher_tag
        G.ARGS.voucher_tag = {}

        for _ = 1, count do
            local key = get_next_voucher_key(true)
            if key and key ~= 'UNAVAILABLE' and G.P_CENTERS[key] then
                keys[#keys + 1] = key
                G.ARGS.voucher_tag[key] = true
            end
        end

        G.ARGS.voucher_tag = previous_tag_pool
        return keys
    end

    local voucher_key = get_next_voucher_key()
    local tag_voucher_keys = select_tag_vouchers(extra_voucher_count)

    for _, old_card in ipairs(old_cards) do
        local removed_card = area:remove_card(old_card)
        if removed_card then
            removed_card:remove()
        end
    end

    local function create_voucher_card(key, is_ante_voucher, from_tag)
        local center = key and G.P_CENTERS[key]
        if not center then return end

        local card = Card(
            area.T.x + area.T.w / 2,
            area.T.y,
            G.CARD_W,
            G.CARD_H,
            G.P_CARDS.empty,
            center,
            {
                bypass_discovery_center = true,
                bypass_discovery_ui = true
            }
        )

        card.shop_voucher = is_ante_voucher or nil
        card.from_tag = from_tag or nil
        create_shop_card_ui(card, 'Voucher', area)
        card:start_materialize()
        area:emplace(card)
    end

    G.GAME.current_round.voucher = voucher_key
    create_voucher_card(voucher_key, true, false)

    for _, key in ipairs(tag_voucher_keys) do
        create_voucher_card(key, false, true)
    end

    area.config.card_limit = math.max(old_card_limit, #area.cards)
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
