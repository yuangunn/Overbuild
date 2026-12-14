# assets.json(세미도트 전체 주문서)을 만든다. 캐릭터는 종족·성별·나이·문화권을 섞는다.
import json
J = []
def add(kind, name, desc, seeds, **kw): J.append({'kind': kind, 'name': name, 'desc': desc, 'seeds': seeds, **kw})
S = iter(range(1000, 9999))
def two(): return [next(S), next(S)]
def one(): return [next(S)]

UNITS = {  # 아군 (48px)
 'shieldbearer': 'a stocky dwarf shield warrior woman with braided red hair, steel plate armor, a huge round blue shield and a short axe',
 'apprentice': 'a young fire mage girl in a red hooded robe, holding a small wooden staff with a flame on top',
 'ranger': 'a slender elf ranger woman with long blonde hair, green hood and leather armor, drawing a longbow',
 'cutthroat': 'a small halfling rogue with a black bandana mask and two curved daggers, crouching low',
 'skeleton_w': 'an armored skeleton soldier with a rusty helmet, a round wooden shield and a sword, glowing blue eye sockets',
 'wolf': 'a dark grey shadow wolf with glowing purple eyes and smoky dark fur, prowling on four legs',
 'frostwitch': 'a pale undead ice witch with long white hair and a tattered blue dress, ice crystals floating around her hands',
 'sniper': 'a gnome sniper with brass goggles and a leather cap holding a long brass rifle taller than himself',
 'golem': 'a bulky stone rune golem with glowing blue runes carved into its body and huge stone fists',
 'necromancer': 'an old necromancer with a long grey beard and a dark purple robe holding a skull-topped staff with green flame',
 'bear': 'a huge bearfolk warrior, a brown bear standing on two legs wearing leather armor and holding a war hammer',
 'stormcaller': 'a dark-skinned storm mage woman with braided white hair and blue robes, lightning crackling between her hands',
 'bladedancer': 'a red-skinned tiefling dancer with small horns and a flowing silk sash holding a curved blade in each hand',
 'monk': 'a bald shaolin monk in orange robes with prayer beads in a martial arts stance with bare fists',
 'archer': 'a korean joseon dynasty archer wearing a black gat hat and a white and blue hanbok coat, holding a short horn bow',
 'swordsman': 'a wandering wuxia swordsman in a wide straw hat and grey robes with one hand on a sheathed sword',
 'taoist': 'an old taoist priest with a long white beard and blue robes holding yellow paper talismans',
 'jiangshimaster': 'a young female taoist sorceress in black robes holding a small bronze bell and a peachwood sword',
 'monkeyking': 'a monkey martial artist with golden fur, a red headband and a long red fighting staff',
 'general': 'a tall east asian general with a long black beard, green robe over lamellar armor, holding a long crescent moon glaive',
 'phoenix': 'a phoenix firebird with blazing orange and gold feathers and a long flaming tail, wings half spread',
 'dragonknight': 'a dragonborn knight with green scales and a dragon head, heavy steel armor and a long spear',
 'shadowlord': 'a dark lord in black spiked armor with a tattered cape and glowing purple eyes, wreathed in shadow',
}
for k, d in UNITS.items(): add('unit', k, d, two(), size=48)
SUMMONS = {  # 소환수 (40px)
 'skeleton': 'a small skeleton minion holding a bone club',
 'spirit': 'a small teal ghost spirit with a wispy tail, translucent and glowing',
 'shade': 'a purple shadow clone of a warrior made of dark smoke with glowing eyes',
}
for k, d in SUMMONS.items(): add('unit', k, d, two(), size=40)
ENEMIES = {  # (이름: 설명, 크기)
 'slime': ('a round green slime blob with two big eyes', 48),
 'goblin': ('a small green goblin with big pointy ears, a ragged brown tunic and a crude wooden club', 48),
 'thrower': ('a small green goblin bomb thrower with a leather cap and a satchel of round black bombs, holding a lit bomb', 48),
 'orc': ('a muscular green orc warrior with tusks, iron armor and a huge cleaver', 48),
 'bat': ('a giant cave bat with red eyes flying with leathery wings spread', 48),
 'shaman': ('a lizardfolk shaman with a feathered headdress and a bone staff with a glowing green gem', 48),
 'skelarcher': ('a skeleton archer with a tattered hood and a bow', 48),
 'demon': ('a red imp demon soldier with small horns, leathery wings and a trident', 48),
 'spider': ('a giant poisonous black spider with glowing purple markings', 48),
 'troll': ('a huge mossy green troll chieftain with a tree trunk club and a bone necklace', 64),
 'scorpion': ('a giant black abyss scorpion with a glowing purple stinger and big pincers', 64),
 'kingslime': ('a big green king slime wearing a small golden crown', 56),
 'slimelet': ('a tiny green baby slime', 32),
 'bomber': ('a crazy goblin carrying a barrel of explosives on his back with a lit fuse', 48),
 'treasure': ('a greedy goblin carrying a huge sack of gold coins on his back, running', 48),
 'priest': ('a hooded cultist necromancer priest in black and red robes holding a skull lantern', 48),
 'wraith': ('a spectral wraith knight in rusted black armor with a glowing blue sword and a tattered cape', 48),
 'dokkaebi': ('a korean dokkaebi goblin with one horn, blue skin, a tiger skin loincloth and a spiked iron club', 48),
 'wisp': ('a floating blue will-o-wisp flame with a little mischievous face', 32),
 'clubber': ('a big red korean dokkaebi ogre with two horns holding a magic wooden club', 48),
 'lantern': ('a haunted red paper lantern yokai with one big eye and a long tongue, floating', 48),
 'jiangshi': ('a chinese hopping vampire jiangshi in a qing dynasty official robe and hat with a yellow paper talisman on the forehead, arms stretched forward', 48),
 'goblinking': ('a fat goblin king with a big golden crown, a fur cape and a jeweled scepter', 64),
 'lich': ('an undead lich king skeleton in ornate purple robes and a crown holding a glowing green orb', 64),
 'gumiho': ('a nine-tailed fox spirit, an elegant woman in a white hanbok with nine fluffy white fox tails and fox ears, blue foxfire floating near her hand', 64),
 'foxclone': ('a small white fox spirit with glowing blue eyes and a wispy tail', 40),
 'boss': ('a huge horned demon lord with dark red skin, black spiked armor, bat wings and a flaming greatsword, menacing', 80),
}
for k, (d, s) in ENEMIES.items(): add('unit', k, d, two(), size=s, colors=28 if s >= 64 else 24)
# 다시 그린 유닛: 첫 두 장에서 뼈가 안 보이거나(해골 병사), 어두워 안 보이거나(그림자 군주·분신),
# 고블린이 사람 피부로 나오거나, 불꽃·등롱이 사람으로 나와 묘사를 고치고 시드 두 개를 더했다 (+5000)
REDO = {
 'skeleton_w': 'a skeleton warrior with clearly visible white bones and a grinning skull, a rusty iron helmet, a round wooden shield and a sword',
 'shadowlord': 'a dark lord in black spiked armor with glowing purple trim and glowing purple eyes, a tattered purple cape, bright purple aura outline',
 'shade': 'a shadow clone of a warrior made of dark purple smoke with a bright glowing purple outline and glowing white eyes',
 'bomber': 'a crazy green-skinned goblin with big pointy ears carrying a wooden barrel of explosives on his back with a lit fuse',
 'treasure': 'a greedy green-skinned goblin with big pointy ears carrying a huge sack of gold coins on his back, running',
 'goblinking': 'a fat green-skinned goblin king with big pointy ears, a big golden crown, a fur cape and a jeweled scepter',
 'wisp': 'a floating ball of blue fire with two big eyes, a will-o-wisp flame spirit with no body and no legs',
 'lantern': 'a floating red paper lantern monster with one big eye in the middle and a long tongue, no arms and no legs',
}
for j in J:
    if j['kind'] == 'unit' and j['name'] in REDO:
        j['desc'] = REDO[j['name']]
        j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][1] + 5000]

CMD = {
 'merchant': 'a cheerful plump merchant with a gold-trimmed hat and a coin purse',
 'seer': 'a blindfolded young woman seer with a glowing third eye mark on her forehead',
 'smith': 'a dwarf blacksmith woman with goggles on her head and soot on her face',
 'lord': 'a young king with a golden crown and a red fur-trimmed cape',
 'twin': 'twin mage siblings, a boy and a girl with matching blue hair, side by side',
 'drill': 'a scarred veteran drill sergeant with an eyepatch and a whistle',
 'resonator': 'an elven scholar holding a glowing crystal tuning fork with floating runes',
 'recruiter': 'a grinning recruiting officer with a big feathered hat holding a scroll',
}
for k, d in CMD.items(): add('portrait', 'cmd_' + k, d, two(), size=64)
# 교관·징병관은 첫 두 장이 현대 군복으로 나와 중세 판타지로 고쳐 다시 그린다
CMD_REDO = {
 'cmd_drill': 'a scarred medieval fantasy veteran drill sergeant with an eyepatch, a leather and chainmail armor and a brass whistle',
 'cmd_recruiter': 'a grinning medieval fantasy recruiting officer with a big feathered tricorn hat, a blue coat and a parchment scroll',
}
for j in J:
    if j['name'] in CMD_REDO:
        j['desc'] = CMD_REDO[j['name']]
        j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][1] + 5000]

ICONS = {
 # 기본 아이템
 'sword': 'a giant greatsword', 'feather': 'a blue wind feather', 'helm': 'a steel knight helmet', 'crystal': 'a glowing blue mana crystal',
 'dice': "a pair of assassin's dice", 'fang': 'a sharp vampire fang', 'charm': 'a protective amulet charm', 'rune': 'a red explosive rune stone', 'ring': 'two twin silver rings',
 # 조합
 'execblade': "an executioner's broad sword", 'stormrune': 'a rune stone crackling with lightning', 'bastion': 'a fortress tower shield', 'infinity': 'a ring shaped like an infinity loop',
 'bloodthirst': 'a blood red sword', 'luckyring': 'a ring with a four leaf clover', 'oath': 'a pink heart amulet', 'arcburst': 'an exploding purple arcane orb',
 'titan': "a titan's stone fist gauntlet", 'quickdraw': 'a quiver of swift arrows', 'twinblade': 'two crossed swords', 'spellspear': 'a glowing magic spear',
 'lastblade': 'a cracked blade glowing red', 'flameblade': 'a flaming greatsword', 'awaken': 'a sword glowing with golden light', 'charger': "a cavalry breastplate",
 'thunderdagger': 'a dagger crackling with lightning', 'hunterfang': 'a wolf fang necklace', 'brokenwing': 'a broken wing charm', 'arcarrow': 'a magic arrow with a glowing feather',
 'sagehelm': "a wizard sage's helmet with a gem", 'stoneheart': 'a heart made of stone', 'regen': 'a green armor with a leaf emblem', 'sunfire': 'a burning armor wreathed in flame',
 'quakeshield': 'a round shield with cracks of earth', 'sagestone': "a sage's purple gemstone", 'salvation': 'a holy healing crystal', 'hymn': 'a small golden harp',
 'vampdice': 'a die dripping with blood', 'luckcharm': 'a lucky horseshoe charm', 'emberdice': 'a die on fire', 'bloodrune': 'a red blood rune stone',
 'lifering': 'a ring with a green life gem', 'bombcharm': 'an amulet with a small bomb', 'guardring': 'a ring with a tiny shield', 'manarune': 'a blue glowing rune scroll',
 'bloodsword': 'a blood soaked greatsword', 'crossbow': 'a double crossbow', 'thornmail': 'a spiked thorny armor', 'wellspring': 'a small magic fountain',
 'fatedice': 'a fate tarot card', 'hungryfang': 'a hungry monster jaw', 'angelcharm': 'an amulet with angel wings', 'chainbomb': 'three bombs tied with a chain',
 'bondring': 'two linked rings',
 # 유물
 'lantern': 'a glowing golden time lantern', 'cloak': 'a dark splitting cloak', 'gloves': "a pair of craftsman's leather gloves", 'prism': 'a rainbow prism crystal',
 'cursed': 'a cursed black greatsword with a skull hilt', 'angel': 'an angel feather quill', 'scope': 'a brass spyglass telescope', 'bigpotion': 'a giant growth potion bottle',
 'bloodvial': 'a vial of vampire blood', 'spring': 'a clockwork spring gear', 'crown': 'a golden crown', 'trident': "a duelist's trident",
 'gourd': 'a drunken master wine gourd', 'seal': 'an imperial jade seal', 'talisman': 'a yellow taoist sealing talisman paper with red writing',
 # 증강체
 'echo': 'a ringing bronze bell with sound waves', 'chain': 'a golden chain sparking', 'soulpact': 'a contract scroll with a ghost', 'frenzy': 'a red frenzy potion boiling',
 'laststand': 'a cracked heroic shield glowing', 'manasurge': 'an overflowing blue mana potion', 'vamp': 'a goblet of blood', 'giant': "a giant's boulder",
 'executioner': "an executioner's axe", 'corpse': 'an exploding skull', 'lonehero': "a lone hero's sword stuck in the ground", 'growth': 'a sprouting green seed',
 'midas': 'a golden hand', 'multishot': 'a fan of three arrows', 'overload': 'a crackling overloaded magic wand', 'martyr': "a martyr's candle",
 'duplicate': 'a magic hand mirror', 'armory': 'a chest full of weapons', 'smite': 'a divine lightning bolt', 'timewarp': 'an hourglass',
 'splitsoul': 'a soul orb half light half dark', 'gate_east': 'a yin yang symbol gate',
 # 특성 (문장 증강체도 같은 그림)
 'guard': "a knight's shield emblem", 'arcane': 'a purple arcane orb emblem', 'hunter': 'a bow and arrow emblem', 'shadow': 'a dagger emblem',
 'undead': 'a skull emblem', 'beast': 'a beast claw emblem', 'east': 'a yin yang emblem',
 # 공명
 'res_infinite': 'a glowing infinity circuit', 'res_storm': 'a lightning tornado', 'res_bomb': 'a ghost holding a bomb', 'res_bloodfrenzy': 'a dripping vampire fang',
 'res_titan': "a mountain titan's helmet", 'res_execution': 'a guillotine', 'res_shotgun': 'a burst of fiery arrows', 'res_legend': 'a golden crown with laurel leaves',
 'res_march': 'glowing ghost footprints', 'res_thunder': "a thunder god's hammer",
 # 화면
 'coin': 'a gold coin', 'heart': 'a red heart', 'heart0': 'an empty grey heart outline', 'shard': 'a glowing star shard crystal', 'codex': 'an old leather book',
 'wave': 'two crossed swords', 'elite': 'a horned skull', 'bossmark': 'a demon crown', 'train': 'a straw training dummy', 'slot': 'a brass key',
 'xp': 'a blue experience gem', 'reroll': 'two circular refresh arrows', 'lock': 'a padlock', 'star': 'a gold star', 'life': 'a red potion heart',
 'gold': 'a pile of gold coins', 'augroll': 'a pair of glowing dice', 'shop6': 'a merchant stall', 'startaug': 'a winged boot',
}
for k, d in ICONS.items(): add('icon', k, d, one(), size=32)
# 첫 장이 분홍 바탕 판을 그려 넣었거나 어두운 UI 위에서 묻히는 아이콘: v2 주문(밝은 색·바탕 판 없음)으로 시드 둘을 더 그린다
ICON_REDO = {
 'stoneheart': 'a grey stone heart with cracks', 'quickdraw': 'a leather quiver with three bright arrows', 'infinity': 'a golden infinity symbol shaped like a figure eight lying on its side',
 'oath': 'a glowing pink heart locket amulet', 'sagehelm': "a blue wizard's helmet with a glowing gem", 'wellspring': 'a small stone fountain with glowing blue water',
 'crossbow': 'a wooden double crossbow', 'thornmail': 'a green armor covered in thorns', 'chainbomb': 'three round bombs tied together with a chain and a lit fuse',
 'bondring': 'two linked golden rings', 'cloak': 'a purple hooded cloak', 'trident': "a golden duelist's trident",
 'executioner': "an executioner's big axe with a red handle", 'multishot': 'a fan of three glowing golden arrows', 'shadow': 'a purple glowing dagger emblem',
 'res_storm': 'a blue lightning tornado', 'res_execution': 'a wooden guillotine with a shining blade', 'flameblade': 'a flaming greatsword',
 'charger': 'a shining steel cavalry breastplate', 'brokenwing': 'a broken white wing charm', 'hungryfang': 'a big monster jaw with sharp teeth',
 'beast': 'a brown beast claw emblem', 'heart0': 'an empty grey heart outline',
 'hunter': 'a wooden hunting bow with a nocked arrow', 'east': 'a black and white yin yang symbol with a golden rim',
 'bastion': 'a big steel tower shield with a stone castle emblem', 'arcarrow': 'a glowing blue magic arrow with a white feather',
 'smite': 'a bright yellow lightning bolt from a white cloud', 'lock': 'a golden padlock', 'gold': 'a pile of shiny gold coins',
 'augroll': 'a pair of white dice with glowing blue pips', 'startaug': 'a brown leather boot with small white wings', 'luckyring': 'a golden ring with a green four leaf clover', 'xp': 'a glowing blue experience gem',
}
for j in J:
    if j['kind'] == 'icon' and j['name'] in ICON_REDO:
        j['desc'], j['style'] = ICON_REDO[j['name']], 'v2'
        j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][0] + 6000]

UI = {  # 이름: (설명, 크기)
 'panel': ('a square panel frame with an ornate dark stone border, gold metal corners and rivets, and an empty dark navy center', (96, 96)),
 'panel_wood': ('a square panel frame with a carved wooden border and brass corners, and an empty parchment center', (96, 96)),
 'tooltip': ('a small square frame with a thin dark wooden border, tiny gold corners, and an empty dark center', (48, 48)),
 'card_silver': ('a vertical fantasy card frame with an ornate polished silver border and an empty dark blue center', (144, 192)),
 'card_gold': ('a vertical fantasy card frame with an ornate shining gold border and an empty dark crimson center', (144, 192)),
 'card_prism': ('a vertical fantasy card frame with an iridescent rainbow prismatic crystal border and an empty dark purple center', (144, 192)),
 'shop_1': ('a small vertical unit card frame with a dull bronze border and an empty dark grey center', (72, 92)),
 'shop_2': ('a small vertical unit card frame with a silver border with blue gems and an empty dark blue center', (72, 92)),
 'shop_3': ('a small vertical unit card frame with a gold border with purple gems and an empty dark purple center', (72, 92)),
 'button': ('a wide horizontal game button, a rounded rectangle of dark carved wood with a thin gold trim, empty', (96, 28)),
 'button_red': ('a wide horizontal game button, a rounded rectangle of red lacquer with a gold trim, empty', (96, 28)),
 'toast': ('a long horizontal parchment scroll ribbon banner, empty', (240, 36)),
 'banner': ('a wide horizontal ornate title banner, red cloth with gold edges and tassels, empty', (320, 48)),
 'slot': ('a square inventory slot frame of dark stone with metal corners, empty center', (36, 36)),
}
for k, (d, wh) in UI.items(): add('ui', k, d, two(), wh=list(wh))

ILLUS = {  # 이름: (설명, 크기)
 'title': ('a band of diverse fantasy adventurers - a dwarf shield maiden, an elf ranger, a fire mage girl and a straw hat swordsman - seen from behind on a cliff before a huge ancient dungeon gate glowing with purple magic, torches, night sky with stars, wide landscape', (640, 360)),
 'ev_peddler': ('a hooded mysterious merchant with glowing eyes holding out an ornate glowing treasure box in a dark dungeon corridor lit by a hanging lantern', (320, 180)),
 'ev_well': ('an old cursed stone well in a dark dungeon chamber, something glittering at the bottom, eerie green glow', (320, 180)),
 'ev_merc': ('a lone mercenary warrior sitting by a small campfire in a dungeon, leaning on a big sword, looking for work', (320, 180)),
 'ev_mirror': ('a dark room with a tall ornate magic mirror, a soldier inside the mirror reaching out a hand', (320, 180)),
 'ev_gambler': ("a gambler's table in a dim tavern with cards, dice and piles of gold coins, a shady dealer smiling", (320, 180)),
 'ev_drill': ('an abandoned training ground with straw training dummies in a row and weapon racks', (320, 180)),
 'ev_barracks': ('an abandoned barracks hall with rows of empty bunk beds and dusty armor stands', (320, 180)),
 'ev_altar': ('an alchemy altar with two glowing slots on a stone table, bubbling flasks and arcane circles', (320, 180)),
 'ev_spring': ('a calm glowing blue mana spring in a quiet cave with crystals', (320, 180)),
 'ev_forge': ('an ancient abandoned dwarven forge in a cave with a huge stone anvil and an eternal fire', (320, 180)),
 'ev_eastern': ('an east asian merchant in silk robes unrolling a bundle of treasures, with a martial artist companion behind him, paper lanterns', (320, 180)),
 'room_shop': ("a wandering merchant's small stall in a dungeon with potions, weapons and a lantern", (320, 180)),
 'room_rest': ('a cozy campfire rest site in a dungeon alcove with bedrolls and a cooking pot', (320, 180)),
 'room_treasure': ('a treasure vault full of gold coins and chests, a few goblins running away with sacks', (320, 180)),
 'victory': ('diverse fantasy heroes raising their weapons in triumph on a hill at golden sunrise', (320, 180)),
 'defeat': ('a fallen torn banner stuck in the ground in a dark dungeon, broken shields around it', (320, 180)),
}
for k, (d, wh) in ILLUS.items(): add('illus', k, d, two(), wh=list(wh), colors=64)
# 도박꾼·거울은 첫 두 장이 현대 복장(턱시도·군복)으로 나와 중세 판타지로 고쳐 다시 그린다
ILLUS_REDO = {
 'ev_gambler': "a medieval fantasy gambler's table in a dim candle-lit tavern with cards, dice and piles of gold coins, a shady hooded rogue dealer smiling",
 'ev_mirror': 'a dark stone room with a tall ornate magic mirror, a medieval fantasy knight in steel armor inside the mirror reaching out a hand',
}
for j in J:
    if j['name'] in ILLUS_REDO:
        j['desc'] = ILLUS_REDO[j['name']]
        j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][1] + 5000]
add('icon', 'app', 'a steel sword and a curved katana crossed over a round shield with a glowing purple crystal', two(), size=128, colors=48)

# 3b 테마 유닛(무협·삼국, LÖVE판에만): 시드를 고정해 둔다
for n, d, sd, size, h in [["drunkard", "an old drunken kung fu master with a red nose and a scruffy grey beard, a shabby brown robe, a big wine gourd on his belt, in a wobbly drunken fist stance", [8001, 8002], 48, 38], ["knifethrower", "a young wuxia heroine in a black and crimson outfit with a hair bun, holding silver throwing knives fanned between her fingers", [8003, 8004], 48, 40], ["fanscholar", "a young wuxia scholar in white and teal silk robes with a topknot, holding an open iron folding fan", [8005, 8006], 48, 40], ["poisoner", "a sinister wuxia poison doctor in dark green robes with a black veil over the mouth, holding a vial of glowing green poison, a wooden medicine box on his back", [8007, 8008], 48, 40], ["swordsaint", "an elderly wuxia sword saint with long white hair and beard in flowing white robes, holding a straight jian sword, small floating spirit swords behind him", [8009, 8010], 48, 41], ["spearman", "an ancient chinese foot soldier in red lacquered lamellar armor and a round iron helmet holding a long spear upright", [8011, 8012], 48, 40], ["crossbowman", "an ancient chinese crossbowman in brown leather armor and a cloth headband aiming a wooden repeating crossbow", [8013, 8014], 48, 39], ["cavalry", "an ancient chinese cavalry general riding a brown warhorse, silver scale armor and a helmet with a white plume, holding a long lance", [8015, 8016], 56, 48], ["strategist", "a calm ancient chinese strategist in white scholar robes and a black silk hat holding a white crane feather fan", [8017, 8018], 48, 40], ["dualswords", "a fierce ancient chinese female general in red and gold armor with a long black ponytail holding a sword in each hand", [8019, 8020], 48, 40]]:
    add('unit', n, d, sd, h=h, size=size, **({'colors': 28} if size > 48 else {}))
for n, d, sd, v2 in [["wulin", "two fists wrapped in white cloth bandages crossed over a small orange flame", [8101, 8102], True], ["sanguo", "a red war banner on a spear with a golden tiger emblem", [8103, 8104], True], ["gate_wulin", "a stone mountain gate with a wooden signboard and two martial arts flags", [8105, 8106], True], ["gate_sanguo", "three crossed war banners in red, blue and green on spears", [8107, 8108], True]]:
    add('icon', n, d, sd, size=32, **({'style': 'v2'} if v2 else {}))

# 확장 유닛 67·소환물 7 (LÖVE판, docs/EXPANSION.md): 이름, 묘사, 칸(48px 기준), 몸 키. 시드는 9001부터 둘씩 고정
XUNITS = [
 ("elfscout", "a young elf scout boy with short silver hair, a moss green cloak and a light shortbow with two arrows nocked at once", 48, 40),
 ("tinker", "a young dwarf tinkerer girl with ginger pigtails, oversized brass goggles and a leather apron, holding a small round bomb with a lit fuse", 48, 34),
 ("squire", "a young squire boy in a white and gold tabard over chainmail, holding a small kite shield with a sun emblem and a short sword", 48, 39),
 ("whelp", "a small baby red dragon with stubby wings and big yellow eyes standing on its hind legs, a tiny flame puffing from its mouth", 48, 30),
 ("bonearcher", "a skeleton archer with a tattered green hood, a bone longbow and glowing green eye sockets", 48, 40),
 ("boar", "a burly boarfolk warrior, a wild boar standing on two legs with big tusks, a fur loincloth and leather bracers, charging with lowered head", 48, 40),
 ("acolyte", "a young dark-skinned acolyte woman in a white and gold hooded robe holding a small golden censer glowing with holy light", 48, 39),
 ("sprout", "a tiny forest sprite child made of wood and leaves with a flower on its head and glowing green eyes", 48, 30),
 ("dwarfguard", "a stout dwarf shield guard with a thick black braided beard, heavy iron armor and a tall rectangular tower shield", 48, 36),
 ("elfblade", "a graceful dark elf blade dancer man with long white hair tied back, purple leather armor and two thin elven sabers", 48, 40),
 ("dragonwarrior", "a muscular bronze-scaled dragonborn warrior with a horned dragon head, a leather war kilt and a heavy axe, a thick tail behind", 48, 42),
 ("bonepriest", "a hunched undead priest in tattered black vestments with a bone mask, holding a staff topped with a ram skull and green candles", 48, 40),
 ("wolfshaman", "an old wolf shaman woman wearing a grey wolf pelt as a hood with face paint, holding a staff with a glowing crescent moon charm", 48, 40),
 ("skyarcher", "a winged celestial archer woman with white feathered wings, silver armor and golden hair, drawing a glowing golden bow", 48, 40),
 ("powderman", "a dwarf grenadier with a bushy brown beard and a powder-stained leather coat, a round black powder keg on his shoulder", 48, 35),
 ("druid", "an elderly elf druid man with a long beard braided with leaves, brown robes and a gnarled wooden staff sprouting green vines", 48, 40),
 ("scalemage", "a slender blue-scaled dragonborn mage woman in flowing teal robes, ice shards floating around her clawed hand", 48, 40),
 ("steamgolem", "a large brass steam golem with a riveted copper body, a smoking chimney on its back, pressure gauges and huge piston fists", 56, 48),
 ("elfcaptain", "a stern elf ranger captain woman with a scar over one eye, dark green leather armor and a feathered cape, aiming a large ornate longbow", 48, 41),
 ("paladin", "a tall paladin knight in polished silver plate armor with a blue cape and a glowing golden warhammer", 48, 42),
 ("dragonrider", "a knight in black armor riding a small black dragon with spread bat wings, holding a long lance", 56, 50),
 ("spiderqueen", "a giant black spider queen with a purple hourglass mark, long hairy legs and glowing red eyes", 56, 40),
 ("graveknight", "an undead knight in rusted black armor with a torn red cape and ghostly blue fire in the helmet visor, holding a jagged greatsword", 48, 42),
 ("artillery", "an old dwarf artillery commander with a white beard and a monocle, a red military coat with brass buttons, beside a small brass cannon", 48, 37),
 ("archmage", "an ancient elf archmage woman with long silver hair and a starry deep blue robe, holding a crystal staff with a glowing star", 48, 41),
 ("archangel", "a majestic archangel with four large white wings, golden armor and a halo, holding a flaming sword", 56, 50),
 ("drake", "a red fire drake with leathery wings, a horned head and a long tail standing on four legs, fire glowing in its open mouth", 56, 42),
 ("lichpriest", "a lich high priest, a skeletal sorcerer in ornate purple and gold robes with a jeweled crown, holding a staff with a floating green soul gem", 48, 42),
 ("wolfking", "a huge white dire wolf king with a scarred face, silver fur and a crown of bones, snarling on four legs", 56, 44),
 ("nightassassin", "a dark elf assassin woman in a black hooded cloak and a purple mask, crouching with two curved daggers", 48, 38),
 ("ironguard", "a dwarf royal guard captain in heavy blackened iron armor with gold trim and a horned helmet, holding a massive hammer and shield", 48, 37),
 ("dragonslayer", "a grizzled middle-aged dragon hunter with a dragon skull helmet and a fur cloak, holding a large harpoon with a rope", 48, 41),
 ("judge", "a tall angelic judge woman with a white blindfold, white and gold armor and small wings, holding a long golden sword", 48, 43),
 ("bonedragon", "a skeletal bone dragon with ragged wings and glowing green fire in its ribcage and eye sockets", 64, 54),
 ("beastmaster", "a muscular orc beast tamer woman with tribal tattoos, a fur vest and a coiled whip, a hawk feather in her hair", 48, 41),
 ("ancientdragon", "an ancient golden dragon with huge wings, long horns and glowing gem scales, majestic and towering", 64, 56),
 ("worldqueen", "a dryad queen with bark skin, a crown of blossoming branches, long leafy green hair and a flowing gown of moss", 48, 44),
 ("mountainking", "a dwarf king with a long braided golden beard, a heavy jeweled crown, gold and mithril armor and a huge glowing runic warhammer", 48, 38),
 ("lightavatar", "an avatar of light, a radiant warrior made of golden light in white armor with a halo and a sword of light", 48, 44),
 ("deathknight", "a death knight in black spiked armor with a skull helm riding a skeletal horse, holding a glowing blue runic sword", 56, 50),
 ("beastking", "a mighty lionfolk king with a golden mane, war paint and bone armor, holding a huge double axe", 56, 48),
 ("chronomancer", "an old gnome chronomancer with a long white beard, a robe covered in clock patterns and a large brass hourglass floating beside him", 48, 34),
 ("legendarcher", "a legendary archer, an elderly elf man with flowing silver hair and a white cloak, drawing a giant bow made of moonlight", 48, 41),
 ("chaosblade", "a chaos swordsman, a tiefling with one red horn and one black horn in mismatched armor, holding a twisted sword crackling with red and purple energy", 48, 42),
 ("shieldmaiden", "a viking shieldmaiden with blonde braids and a fur cloak, a round painted wooden shield and a short axe", 48, 40),
 ("runepriest", "an old norse rune priest with a long grey beard and a raven feather cloak, glowing blue rune stones floating around his staff", 48, 40),
 ("berserker", "a huge red-bearded viking berserker, bare chested with a bear pelt hood, holding two axes, eyes glowing with rage", 48, 43),
 ("valkyrie", "a valkyrie warrior woman with a winged helmet, silver scale armor and white wings, holding a spear and a round shield", 48, 42),
 ("frostgiant", "a towering frost giant king with blue skin, an icy beard, a crown of ice and a massive frozen club", 64, 58),
 ("mummy", "a shambling egyptian mummy wrapped in old yellowed bandages with one arm outstretched and glowing amber eyes", 48, 40),
 ("scorpionarcher", "a desert scorpionfolk archer with a scorpion tail, sand colored armor and a curved composite bow", 48, 40),
 ("jackal", "a jackal-headed guardian warrior in gold and black egyptian armor holding a curved khopesh sword", 48, 42),
 ("sandshaman", "a desert sand shaman woman in layered sand colored veils and gold jewelry, swirling sand around her hands", 48, 40),
 ("pharaoh", "a pharaoh king in a blue and gold striped headdress with a golden mask face, holding a crook and flail, glowing eyes", 48, 42),
 ("deckhand", "a scrappy young pirate deckhand with a striped shirt and a red bandana, a flintlock pistol in each hand", 48, 38),
 ("mermaid", "a mermaid singer with a teal fish tail and long coral pink hair, holding a large seashell", 48, 38),
 ("piratecaptain", "a pirate captain woman with a tricorn hat, a long red coat, a hook hand and a cutlass", 48, 41),
 ("cannoneer", "a stocky pirate gunner with a peg leg and an eyepatch beside a heavy iron cannon on wheels", 48, 38),
 ("krakenlord", "a kraken lord, a giant purple octopus monster with many tentacles, a crown of coral and glowing yellow eyes", 64, 52),
 ("gladiator", "a gladiator in a bronze helmet with a red crest, a net in one hand and a trident in the other, leather armor and a red loincloth", 48, 41),
 ("amazon", "an amazon archer woman with dark skin, bronze armor and a red cloak, drawing a recurve bow", 48, 41),
 ("medusa", "a gorgon woman with green scales and living snakes for hair, a serpent tail and glowing yellow eyes, holding a small bronze shield", 48, 40),
 ("minotaur", "a huge minotaur with a bull head, large horns and brown fur, holding a giant double-bladed axe", 56, 50),
 ("thunderpriest", "an elderly greek priest of thunder with a white beard, a white toga and a golden laurel, holding a lightning bolt in his raised hand", 48, 42),
 ("dragonking", "an east asian dragon king with blue dragon horns and long whiskers in ornate blue and gold imperial robes, holding a glowing pearl", 48, 43),
 ("wulinlord", "a martial arts grandmaster with long black hair and a stern face, black and gold robes and a sword on his back, arms crossed", 48, 42),
 ("redhare", "a fierce ancient chinese warlord riding a red horse, ornate armor with long pheasant feathers on the helmet, holding a crescent halberd", 56, 48),
]
for i, (n, d, size, h) in enumerate(XUNITS):
    add('unit', n, d, [9001 + i * 2, 9002 + i * 2], h=h, size=size, **({'colors': 28} if size > 48 else {}))
XSUMMONS = {
 'spiderling': 'a small black spider with glowing red eyes',
 'vine_s': 'a small living vine creature with leaves and a flower bud head',
 'beastpet': 'a tame brown hunting hound with a leather collar',
 'tentacle': 'a single purple octopus tentacle rising from a small puddle of water',
 'spirit_s': 'a small golden light spirit with a glowing orb body and tiny wings',
 'turret': 'a small brass clockwork turret on three legs with a little cannon',
 'mummy_s': 'a small mummy minion wrapped in bandages',
}
for i, (n, d) in enumerate(XSUMMONS.items()): add('unit', n, d, [9301 + i * 2, 9302 + i * 2], size=40)
# 다시 그린 것 (첫 두 시드가 사람 모양·흰 말로 나옴): 묘사를 바꾸고 시드 +5000
XREDO = {"spiderling": "a tiny black spider bug with eight long thin legs and glowing red eyes, an animal seen from the side", "spirit_s": "a glowing golden wisp, a floating ball of warm light with two small eyes and little wings of light, a magic creature", "deathknight": "a death knight in black spiked armor with a skull helm riding a skeletal undead horse made of bare bones with glowing blue eyes, holding a glowing blue runic sword"}
for j in J:
    if j['kind'] == 'unit' and j['name'] in XREDO:
        j['desc'] = XREDO[j['name']]; j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][1] + 5000]
# 확장 아이콘 62 (XIREDO: 물건이 자홍으로 칠해져 나온 것은 색을 적어 다시) (특성 12 · 고유 16 · 문 4 · 증강체 18 · 인연 12), v2 프롬프트
XICONS = {
 'brawler': 'a pair of spiked leather gauntlets', 'healer': 'a golden holy chalice with soft white light', 'summoner': 'a glowing purple summoning circle with runes',
 'gunner': 'a small brass cannon', 'dragon': 'a red dragon head in profile', 'elf': 'a silver elven leaf brooch with a green gem',
 'dwarf': 'a dwarven anvil with a hammer', 'celestial': 'a pair of white angel wings around a golden halo', 'valhalla': 'a viking battle axe with norse runes',
 'tomb': 'a golden egyptian ankh', 'plunder': 'an open treasure chest overflowing with gold coins', 'epic': 'a golden laurel wreath',
 'uq_ancient': 'a golden dragon eye with a slit pupil', 'uq_worldtree': 'a great glowing world tree', 'uq_mountain': 'a dwarven golden crown with runes',
 'uq_descent': 'a beam of holy light descending with white feathers', 'uq_deathmarch': 'a black skull with blue ghost flames', 'uq_wildroar': 'a roaring lion head',
 'uq_timewarp': 'a broken brass pocket watch with swirling blue light', 'uq_bullseye': 'an arrow hitting the center of a red target', 'uq_chaos': 'a swirling red and purple chaos orb',
 'uq_ragnarok': 'a curved war horn wreathed in flames', 'uq_sunking': 'a golden winged sun disk', 'uq_kraken': 'a curling purple kraken tentacle',
 'uq_olympus': 'a golden lightning bolt over white clouds', 'uq_pearl': 'a glowing blue dragon pearl', 'uq_peerless': 'a straight sword with a red tassel, glowing',
 'uq_matchless': 'a crescent halberd with a red tassel',
 'gate_valhalla': 'a wooden longhouse gate with two carved dragon heads', 'gate_tomb': 'a desert pyramid entrance', 'gate_plunder': 'a wooden ship steering wheel',
 'gate_epic': 'a white marble greek temple with columns',
 'goldenegg': 'a shiny golden egg with sparkles', 'bigspender': 'a heavy purse of gold coins with a gem', 'growthspurt': 'a green sprout growing tall with sparkles',
 'uniquex2': 'a golden crown with two glowing stars', 'bondhint': 'a red string tied in a knot', 'classpeak': 'a snowy mountain peak with a small golden flag',
 'originblood': 'a glowing red drop in a crystal vial', 'smallgiant': 'a tiny mouse wearing a knight helmet holding a big sword', 'elitedrill': 'a wooden training dummy with a target',
 'goldmine': 'a mine cart full of gold ore', 'freeroll': 'two dice with a green circular arrow', 'dragonhoard': 'a pile of gold coins under a dragon claw',
 'feast': 'a roast meat leg and a cup of wine on a plate', 'vanguard': 'a steel spear crossed over a shield', 'rearguard': 'a quiver of arrows behind a wooden barricade',
 'finisher': 'a sharp dagger with a red drop on the tip', 'seedoflife': 'a glowing green seed with a small leaf inside a light bubble', 'fivecrowns': 'five small golden crowns in a circle',
 'b_master': 'a teacup next to a sheathed sword', 'b_marksmen': 'three crossed arrows', 'b_dragonknight': 'a dragon wing and a lance crossed',
 'b_forest': 'a green ribbon tied around a wooden bow', 'b_forge': 'two hammers crossed over an anvil', 'b_pact': 'a purple glowing scroll with a skull seal',
 'b_judgment': 'golden scales of justice with small wings', 'b_pack': 'three wolf paw prints', 'b_flame': 'two flames intertwined',
 'b_frost': 'a snowflake and an ice crystal', 'b_sea': 'a seashell with musical notes', 'b_gods': 'a lightning bolt and an ice spear crossed',
}
for i, (n, d) in enumerate(XICONS.items()): add('icon', n, d, [9401 + i * 2, 9402 + i * 2], size=32, style='v2')
XIREDO = {"valhalla": "a steel viking battle axe with a brown wooden handle and glowing blue norse runes", "uq_matchless": "a steel crescent moon halberd blade on a long brown wooden pole", "b_marksmen": "three brown wooden arrows with white feathers crossed", "b_dragonknight": "a green dragon wing and a silver knight lance crossed", "b_forge": "two iron hammers with brown wooden handles crossed over a grey iron anvil", "b_pack": "three grey wolf paw prints"}
for j in J:
    if j['kind'] == 'icon' and j['name'] in XIREDO:
        j['desc'] = XIREDO[j['name']]; j['seeds'] = j['seeds'] + [j['seeds'][0] + 5000, j['seeds'][1] + 5000]

# 주의: assets.json에는 이 파일에 없는 손 수정(기존 유닛 몸 키 h, 물약·회수기 아이콘)이 있다. 다시 만들 때는 새 항목만 붙인다
# 화면 960×540: 유닛은 위 숫자(48px 기준)의 1.5배로 줄인다 (몸 키 h·칸 size·색 수). 게임은 1:1로 그린다
for j in J:
    if j['kind'] == 'unit':
        j['size'] = round(j.get('size', 48) * 1.5)
        if 'h' in j: j['h'] = round(j['h'] * 1.5)
        j['colors'] = round(j.get('colors', 24) * 4 / 3)
        j['x15'] = True
json.dump(J, open('assets.json', 'w'), ensure_ascii=False, indent=0)
from collections import Counter
c = Counter(j['kind'] for j in J); n = sum(len(j['seeds']) for j in J)
print(dict(c), '그림', n)
