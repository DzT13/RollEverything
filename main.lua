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

    -- Keep the old cards in the area while choosing replacements. The vanilla
    -- voucher pool checks G.shop_vouchers to avoid offering the same voucher
    -- more than once in the shop.
    local old_cards = snapshot_cards(area)

    for _, old_card in ipairs(old_cards) do
        -- Voucher Tag stock uses the separate tag pool in vanilla.
        local voucher_key = get_next_voucher_key(not old_card.shop_voucher)
        local voucher_center = voucher_key and G.P_CENTERS[voucher_key]

        -- If the pool does not resolve to a registered center, keep the
        -- existing card instead of removing it.
        if voucher_center then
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

            new_card.shop_voucher = old_card.shop_voucher
            create_shop_card_ui(new_card, 'Voucher', area)
            new_card:start_materialize()

            area:remove_card(old_card)
            old_card:remove()
            area:emplace(new_card)

            -- The normal ante voucher is tracked separately from the card
            -- area, so keep the saved round state in sync with the new card.
            if new_card.shop_voucher then
                G.GAME.current_round.voucher = voucher_key
            end
        end
    end
end

local function reroll_shop_boosters()
    local area = G.shop_booster
    if not area or not area.cards or not area.T then
        return
    end

    -- used_packs is the source of truth for the two vanilla Booster slots.
    -- A purchased pack is marked 'USED' before it leaves G.shop_booster.
    -- Rebuild every available slot from this state instead of relying on
    -- #area.cards, which shrinks whenever a pack is opened.
    local used_packs = G.GAME.current_round.used_packs or {}
    G.GAME.current_round.used_packs = used_packs

    local replacement_keys = {}
    for pack_position = 1, 2 do
        if used_packs[pack_position] ~= 'USED' then
            local pack_center = get_pack('shop_pack')

            if pack_center and pack_center.key and G.P_CENTERS[pack_center.key] then
                replacement_keys[pack_position] = pack_center.key
            elseif used_packs[pack_position] and G.P_CENTERS[used_packs[pack_position]] then
                -- If the pack pool is temporarily empty, retain the current
                -- pack instead of silently deleting an available shop slot.
                replacement_keys[pack_position] = used_packs[pack_position]
            end
        end
    end

    -- Clear only cards that are still in the shop. Purchased packs have
    -- already left this area and their 'USED' slot markers are preserved.
    local old_cards = snapshot_cards(area)
    for _, old_card in ipairs(old_cards) do
        local removed_card = area:remove_card(old_card)
        if removed_card then
            removed_card:remove()
        end
    end

    -- Recreate all available positions. A slot marked 'USED' stays empty;
    -- every other slot receives a new Booster Pack with its original index.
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
