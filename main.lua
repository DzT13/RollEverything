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

local function reroll_shop_vouchers()
    local area = G.shop_vouchers
    if not area or not area.cards or not area.T then
        return
    end

    -- Keep old Voucher cards in the area while choosing replacements.
    -- get_current_pool('Voucher') checks the shop area to avoid duplicates.
    local old_cards = snapshot_cards(area)
    local extra_voucher_count = 0
    for _, old_card in ipairs(old_cards) do
        if not old_card.shop_voucher then
            extra_voucher_count = extra_voucher_count + 1
        end
    end

    local function create_voucher_card(voucher_key, is_ante_voucher)
        local voucher_center = voucher_key and G.P_CENTERS[voucher_key]
        if not voucher_center then
            return false
        end

        local new_card = Card(
            area.T.x + area.T.w / 2,
            area.T.y,
            G.CARD_W,
            G.CARD_H,
            G.P_CARDS.empty,
            voucher_center,
            {
                bypass_discovery_center = true,
                bypass_discovery_ui = true
            }
        )

        new_card.shop_voucher = is_ante_voucher
        create_shop_card_ui(new_card, 'Voucher', area)
        new_card:start_materialize()
        area:emplace(new_card)

        if is_ante_voucher then
            G.GAME.current_round.voucher = voucher_key
        end

        return true
    end

    -- Always stock the regular ante Voucher slot, even if the previous
    -- Voucher was already redeemed before the player pressed Reroll.
    local voucher_key = get_next_voucher_key()
    create_voucher_card(voucher_key, true)

    -- Preserve any additional Voucher Tag slots, but give each a new card.
    -- Creating each card before selecting the next one lets the vanilla pool
    -- see the previous replacement and avoid duplicate stock.
    for _ = 1, extra_voucher_count do
        local extra_voucher_key = get_next_voucher_key(true)
        create_voucher_card(extra_voucher_key, false)
    end

    -- Remove the old stock only after replacement selection is complete.
    for _, old_card in ipairs(old_cards) do
        local removed_card = area:remove_card(old_card)
        if removed_card then
            removed_card:remove()
        end
    end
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
