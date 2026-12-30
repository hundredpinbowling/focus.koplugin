-- The random phrase a reader types to end a focus session early.

require("random") -- seeds math.random, once per run of KOReader

local WORDS = {}
for word in ([[
    able acorn acre air ankle apple april apron arch arm arrow autumn baby
    back badge bag bake ball band bank barn base basket bath beach bean bear
    bed bee bell belt bench berry bike bird blanket block blue board boat
    body bone book boot bottle bowl box branch brave bread brick bridge
    brown brush bucket bus butter button cabin cake calm camel camp candle
    canoe card carpet carrot cart castle cat chain chair chalk cheese cherry
    chest church circle city clay clean clock cloud clover coat coffee coin
    cold comb cook copper corn cotton cow crab cream crow crown cup curtain
    dance dark deer desk dinner dish dog door dove dream dress drum duck
    dust eagle ear early earth east egg elbow elm evening eye face farm
    feather fence fern field finger fire fish flag flame floor flour flower
    fog forest fork fox frame frog fruit garden gate ghost giant glass glove
    goat gold goose grain grape grass green guitar hair hammer hand harbor
    hat hay hazel heart hill honey hook horse house ice ink iron island ivy
    jacket jam jar jelly juice june kettle key king kitchen kite knee ladder
    lake lamb lamp lantern lawn leaf lemon letter light lily lion lunch map
    maple march market meadow milk mill mint mirror moon morning moss mouse
    music nail neck needle nest night north nose nut oak ocean onion orange
    oven owl paint palm paper park path peach pear pearl pen pencil pepper
    piano pillow pine pink pipe plane plant plate plum pocket pond pony
    potato purple queen quiet quilt rabbit rain red ribbon rice ring river
    road robin rock roof room root rope rose sail salt sand scarf school sea
    seed sheep shell ship shirt shoe shop silk silver sister sky sleep snow
    soap sock sofa song soup south spoon spring square stair star steam
    stone storm street sugar summer sun swan table tea tent thumb tiger
    toast tower town train tree tulip turtle uncle valley violet wagon wall
    warm water wave west wheat wheel white willow wind window winter wolf
    wood wool yellow zebra
]]):gmatch("%a+") do
    table.insert(WORDS, word)
end

local WORDS_PER_PHRASE = 4

local exitphrase = {}

function exitphrase.generate()
    local picked, phrase = {}, {}
    while #phrase < WORDS_PER_PHRASE do
        local word = WORDS[math.random(#WORDS)]
        if not picked[word] then
            picked[word] = true
            table.insert(phrase, word)
        end
    end
    return table.concat(phrase, " ")
end

local function normalize(text)
    return (text:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

function exitphrase.matches(typed, phrase)
    return normalize(typed) == normalize(phrase)
end

return exitphrase
