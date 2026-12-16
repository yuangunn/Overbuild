-- 사건 결과 컷씬 (확장, docs/PROGRESSION.md 6절). 사건 선택지를 고르면 ui/scene.lua 장면으로 넘어가 대사를 보인 뒤 원정 화면으로 돌아온다.
-- 규칙(상태 변경)은 고르는 순간 run.eventPick이 이미 적용했다. 장면은 결과를 말로 보여 줄 뿐이다.
-- S[사건 id][선택지 글] = 줄 목록, 또는 { [c.out] = 줄 목록 } (우물·팔씨름처럼 결과가 무작위인 것).
-- 줄: { 말한 사람, 글, face = 표정 }. 말한 사람: nil(서술) · 'cmd'(지금 사령관, react = 반응 갈래면 REACT에서 고른다) · 사건 인물 id(NPC).
-- 글 '$msg'는 run.eventPick이 돌려준 결과 글(합류한 유닛 이름 등)로 바뀐다.
local SC = require 'core.data.scenes'

local M = {}

-- 사건 인물. temp = 큰 초상(assets/busts/npc_<id>.png)이 없을 때 대신 쓸 유닛 카드 그림.
-- look·faces = ComfyUI로 큰 초상을 그릴 때 쓰는 겉모습과 표정 이름 (docs/PROGRESSION.md 7절 '사건 인물')
M.NPC = {
  hooded = { name = '두건 상인', temp = 'poisoner', look = 'thin merchant in a deep black hood, face half in shadow, crooked grin, holds a glowing small box', faces = { 'smile', 'serious' } },
  merc = { name = '용병 그렌', temp = 'swordsman', look = 'scarred middle-aged mercenary, short beard, dented leather armor, greatsword on back', faces = { 'smile', 'serious' } },
  mirror = { name = '거울 속 병사', temp = 'ironguard', look = 'pale soldier in old silver armor, slightly translucent glassy skin, sad empty eyes', faces = { 'sad', 'smile' } },
  gambler = { name = '도박꾼', temp = 'knifethrower', look = 'slick gambler with slicked hair, red vest, playing cards between fingers, gold tooth', faces = { 'smile', 'serious' } },
  keeper = { name = '훈련장지기', temp = 'gladiator', look = 'old grizzled drill master, bald with thick white mustache, wooden training sword, worn tunic', faces = { 'serious', 'smile' } },
  easterner = { name = '동방 상인', temp = 'fanscholar', look = 'east asian silk merchant in blue hanbok-like robe and gat hat, thin mustache, silk bundle', faces = { 'smile', 'serious' } },
  knight = { name = '기사 알베른', temp = 'paladin', look = 'young knight with short brown hair, bloodied plate armor with a lion crest, bandaged forehead', faces = { 'hurt', 'smile', 'serious' } },
  mapper = { name = '지도 장수', temp = 'deckhand', look = 'wiry young map peddler with goggles on forehead, satchel full of rolled maps, eager grin', faces = { 'smile', 'flustered' } },
  hatchling = { name = '새끼 용', temp = 'whelp', look = 'tiny red baby dragon with eggshell on its head, big round eyes', faces = { 'smile' } },
  lender = { name = '고리대금업자 몰트', temp = 'tinker', look = 'plump moneylender in fur-trimmed coat, monocle, ledger and coin purse, oily smile', faces = { 'smile', 'serious' } },
  pilgrim = { name = '순례자', temp = 'acolyte', look = 'gentle old woman pilgrim in grey travel cloak, holding a warm lantern, kind wrinkled face', faces = { 'smile' } },
  bugler = { name = '나팔수', temp = 'spearman', look = 'young soldier with a brass war horn, torn banner on his shoulder, shouting with energy', faces = { 'smile', 'serious' } },
  master = { name = '명장 도르반', temp = 'mountainking', look = 'old dwarf master smith, braided white beard, leather apron, hammer on shoulder, stern', faces = { 'serious', 'smile' } },
  collector = { name = '수집가', temp = 'chronomancer', look = 'fussy noble collector with round spectacles, velvet coat, magnifying glass, excited eyes', faces = { 'smile', 'flustered' } },
  librarian = { name = '서고지기', temp = 'lichpriest', look = 'hooded ancient archivist, glowing runes on sleeves, face hidden except glowing eyes, holding a sealed tome', faces = { 'serious' } },
  guardian = { name = '문의 수호자', temp = 'lightavatar', look = 'tall armored gate guardian, faceless helm with light pouring from the visor, chains on shoulders', faces = { 'serious' } },
  stargazer = { name = '점성술사', temp = 'stormcaller', look = 'dreamy young astrologer with star-patterned robe, long silver hair, small brass telescope', faces = { 'smile', 'serious' } },
  captain = { name = '용병 대장', temp = 'berserker', look = 'big laughing mercenary captain, red beard, tankard in hand, fur cloak, many scars', faces = { 'smile', 'serious' } },
}
for id, n in pairs(M.NPC) do
  SC.WHO[id] = n.name
  SC.BUST[id] = { img = 'npc_' .. id, temp = 'assets/cards/' .. n.temp .. '.png' }
end

-- 사령관의 반응 (말투는 core/data/scenes.lua M.LINES와 같게). 갈래: pay 값을 치름 · take 받음 · refuse 지나침 · risk 걸어 봄 · gain 좋은 결과 · loss 나쁜 결과
M.REACT = {
  rian = { pay = { '값은 치르지. 대신 제대로 된 걸로.', '아깝지만, 필요한 거야.' }, take = { '좋아, 같이 가자.', '받아 둘게.' },
    refuse = { '지금은 됐어.', '그냥 지나가자.' }, risk = { '한번 걸어 보자.', '쌓는 건 늘 도박이었어.' },
    gain = { '나쁘지 않네.', '이건 쓸 데가 있겠어.' }, loss = { '…아무것도 없네.', '다음엔 운이 따르겠지.' } },
  smith = { pay = { '값은 치르마. 물건만 확실하면.', '돈 아까운 줄은 알아라.' }, take = { '쓸 만한지 두고 보지.', '좋다, 챙겨 가지.' },
    refuse = { '필요 없다.', '갈 길이 바쁘다.' }, risk = { '쇠도 한 번은 불에 넣어 봐야 안다.', '해 보지.' },
    gain = { '흠, 좋은 물건이군.', '제법이다.' }, loss = { '헛손질이군.', '쇳물만 버렸어.' } },
  merchant = { pay = { '비싸지만… 투자라고 치죠!', '흥정은 다음에 하고, 일단 살게요.' }, take = { '공짜는 언제나 환영이에요.', '좋아요, 거래 성립!' },
    refuse = { '이건 남는 게 없어요.', '다음 손님 기다리세요~' }, risk = { '판돈 걸어 볼까요?', '장사꾼은 감으로 사는 거예요.' },
    gain = { '대박! 남는 장사네요.', '이건 비싸게 팔리겠다!' }, loss = { '아, 손해다 손해.', '오늘 장사는 망했네요.' } },
  seer = { pay = { '대가는 정해져 있다.', '치러라. 길이 열린다.' }, take = { '이것도 보았다.', '받아 두어라.' },
    refuse = { '이 길이 아니다.', '지나가라.' }, risk = { '결과는 아직 흐리다.', '반은 보이고 반은 안 보인다.' },
    gain = { '본 대로다.', '좋은 징조다.' }, loss = { '보지 못한 쪽이었군.', '흐린 쪽이 나왔다.' } },
  drill = { pay = { '훈련엔 돈이 든다.', '좋아, 지불한다.' }, take = { '신병 하나 추가!', '받아. 쓸모는 내가 만든다.' },
    refuse = { '시간 낭비다. 출발!', '정렬! 지나간다.' }, risk = { '겁먹지 마라.', '한 번 붙어 본다.' },
    gain = { '합격.', '잘했다.' }, loss = { '…다시.', '실패도 훈련이다.' } },
  twin = { pay = { '비싸— 그래도 사자.', '하나 줄고— 하나 생기고.' }, take = { '우리 거야— 맞아, 우리 거.', '같이 가자— 셋이서!' },
    refuse = { '됐어— 안 해.', '그냥 가— 응, 그냥.' }, risk = { '해 볼까— 해 보자!', '반반이야— 그럼 걸어!' },
    gain = { '됐다— 됐어!', '봤지?— 봤지!' }, loss = { '꽝이다— 꽝.', '아깝다— 진짜 아깝다.' } },
  lord = { pay = { '값은 치르겠소.', '왕관은 없어도 셈은 하오.' }, take = { '고맙게 받겠소.', '그대의 뜻을 받겠소.' },
    refuse = { '사양하겠소.', '갈 길이 머오.' }, risk = { '운에 맡겨 보겠소.', '한 번 걸어 보지.' },
    gain = { '훌륭하오.', '좋은 거래였소.' }, loss = { '…이럴 수도 있지.', '잃은 것은 다시 찾으면 되오.' } },
  recruiter = { pay = { '좋아, 금화 한 줌!', '값은 낸다. 대신 물건 좋아야 해!' }, take = { '선원 하나 추가다!', '하하, 좋아! 배에 태워!' },
    refuse = { '배 띄워! 지나간다!', '흥, 필요 없어.' }, risk = { '한탕 걸어 보자고!', '바다는 원래 도박이야!' },
    gain = { '하하! 대박이다!', '보물이다, 보물!' }, loss = { '상어 밥이 됐군.', '빈 그물이다…' } },
  resonator = { pay = { '비용 대비 효과는… 해 보죠.', '지불할게요. 기록할 가치가 있어요.' }, take = { '흥미로운 표본이에요.', '받을게요. 관찰해 보죠.' },
    refuse = { '변수가 너무 많아요.', '이번엔 넘어가죠.' }, risk = { '확률은 반반이에요.', '실험해 보죠.' },
    gain = { '가설이 맞았어요.', '좋은 결과예요.' }, loss = { '실패도 자료예요.', '음, 예상 밖이네요.' } },
}
local FACE = { pay = 'serious', take = 'smile', refuse = nil, risk = 'serious', gain = 'smile', loss = 'sad' }

local function cmd(react) return { 'cmd', react = react } end
local N = function(t) return { nil, t } end -- 서술
local MSG = { nil, '$msg' }

M.S = {
  peddler = {
    ['생명 1을 낸다'] = { { 'hooded', '좋아, 거래 성립이야.', face = 'smile' }, N('상인이 손끝으로 가슴을 짚자, 숨 하나가 빠져나간다.'), cmd('pay'),
      { 'hooded', '상자는 열어 봐야 알지. 골라 봐.' } },
    ['지나친다'] = { cmd('refuse'), { 'hooded', '목숨 아까운 줄은 아는군. 또 보자고.', face = 'smile' } },
  },
  well = {
    ['10골드를 던진다'] = {
      hit = { N('동전이 물에 닿는 소리가 한참 뒤에야 들린다.'), N('물이 끓어오르더니, 무언가 두 개가 떠오른다.'), cmd('gain') },
      miss = { N('동전이 물에 닿는 소리가 한참 뒤에야 들린다.'), N('그뿐이다. 우물은 다시 조용해진다.'), cmd('loss') },
    },
    ['지나친다'] = { cmd('refuse'), N('우물 바닥의 빛이 한 번 깜빡이고 꺼진다.') },
  },
  merc = {
    ['고용한다'] = { { 'merc', '진짜? 먹여만 주면 어디든 가지.', face = 'smile' }, cmd('take'), { 'merc', '내 밑에서 제일 쓸 만한 놈을 붙여 주지. 나는 다음 일자리나 찾아보고.' } },
    ['돈을 쥐여 보낸다'] = { cmd('refuse'), { 'merc', '…동정은 됐는데, 돈은 받지.', face = 'serious' }, N('용병은 금화를 세어 보고는 손을 들어 보이고 떠난다.') },
  },
  mirror = {
    ['손을 잡는다'] = { { 'mirror', '드디어… 밖이다.', face = 'smile' }, N('거울 표면이 물결치더니 병사가 걸어 나온다. 어딘가 낯익은 얼굴이다.'), cmd('take') },
    ['지나친다'] = { { 'mirror', '가지 마라. 여기는 너무 오래…', face = 'sad' }, cmd('refuse'), N('등 뒤에서 거울을 두드리는 소리가 한동안 이어진다.') },
  },
  gambler = {
    ['증강체를 건다'] = { { 'gambler', '좋아, 배짱 있는 손님이군.', face = 'smile' }, N('패가 섞이고, 내건 힘 하나가 탁자 위에서 사라진다.'), N('$msg'), cmd('risk'),
      { 'gambler', '자, 뒤집어 봐. 오늘 운은 그쪽 편일지도.' } },
    ['지나친다'] = { cmd('refuse'), { 'gambler', '겁쟁이는 오래 살지. 재미는 없지만.', face = 'serious' } },
  },
  drill = {
    ['6골드로 교관을 부른다'] = { { 'keeper', '이 늙은이를 부른 값은 하겠네. 전원, 줄 서!', face = 'serious' }, N('해가 질 때까지 허수아비가 쓰러지고 또 세워진다.'), cmd('pay'),
      { 'keeper', '이 정도면 쓸 만하네. 가게.', face = 'smile' }, MSG },
    ['혼자 훈련한다'] = { { 'keeper', '돈 없으면 이거라도 가져가게. 내가 쓰던 교본이야.', face = 'smile' }, cmd('take'), MSG },
  },
  barracks = {
    ['병영을 차지한다'] = { N('빈 침상에 짐을 푼다. 병사들이 쉴 자리가 넉넉하다.'), cmd('risk'), MSG, N('무언가 큰 것들이 냄새를 맡았다.') },
    ['지나친다'] = { cmd('refuse'), N('병영 문을 다시 닫는다. 땅울림이 멀어진다.') },
  },
  altar = {
    ['아이템 둘을 바친다'] = { N('두 물건이 홈에 닿자 녹아내려 한데 섞인다.'), MSG, cmd('gain') },
    ['지나친다'] = { cmd('refuse'), N('제단의 홈에 먼지만 쌓여 있다.') },
  },
  spring = {
    ['샘물을 마신다'] = { N('차가운 물이 목을 타고 내려간다. 머릿속이 맑아진다.'), cmd('gain'), MSG },
    ['동전을 건진다'] = { N('샘 바닥에 누군가 던진 동전이 수북하다.'), cmd('take'), MSG },
  },
  forge = {
    ['20골드를 바친다'] = { N('금화가 화로 속에서 녹아 모루 위로 흘러내린다.'), cmd('pay'), N('쇳물이 식자, 모루 위에 낯선 물건 셋이 놓여 있다.') },
    ['생명 1을 바친다'] = { N('화로에 손을 대자 불길이 핏줄을 따라 올라온다.'), cmd('risk'), N('화로가 눈부시게 타오르고, 빛나는 무기 셋이 떠오른다.') },
    ['지나친다'] = { cmd('refuse'), N('화로는 주인 없이 계속 탄다.') },
  },
  eastern = {
    ['10골드로 길을 묻는다'] = { { 'easterner', '동쪽으로 가는 길이라면, 내가 걸어온 길이오.', face = 'smile' }, cmd('pay'), MSG },
    ['12골드로 보물을 산다'] = { { 'easterner', '눈이 높으시오. 동쪽에서도 귀한 물건이오.', face = 'smile' }, cmd('pay'), MSG },
    ['지나친다'] = { { 'easterner', '인연이 아닌가 보오. 길 조심하시오.' }, cmd('refuse') },
  },
  knight = {
    ['6골드로 치료한다'] = { { 'knight', '…누구십니까. 저를 왜…', face = 'hurt' }, cmd('pay'), N('상처를 동여매자 기사가 겨우 몸을 일으킨다.'),
      { 'knight', '알베른이라 합니다. 이 빚은 반드시 갚겠습니다.', face = 'serious' } },
    ['갑옷을 벗겨 판다'] = { { 'knight', '…', face = 'hurt' }, N('기사는 눈을 감은 채 말이 없다. 갑옷은 무겁고, 값이 꽤 나간다.'), cmd('take'), MSG },
  },
  knight_reward = {
    ['상자를 연다'] = { { 'knight', '약속대로 찾아왔습니다. 성을 되찾았습니다.', face = 'smile' }, { 'knight', '가문 대대로 내려온 상자입니다. 필요한 것을 가져가십시오.' }, cmd('take') },
    ['검술을 배운다'] = { { 'knight', '약속대로 찾아왔습니다. 성을 되찾았습니다.', face = 'smile' }, { 'knight', '물건보다 이게 낫겠군요. 제 검을 보여 드리지요.', face = 'serious' },
      N('알베른의 검끝을 따라 병사들의 자세가 바뀐다.'), cmd('gain'), MSG },
  },
  mapseller = {
    ['8골드로 산다'] = { { 'mapper', '좋은 선택이에요! 나머지 반쪽은 표시한 데 묻혀 있어요.', face = 'smile' }, cmd('pay'),
      { 'mapper', '가는 길에 꼭 들러 보세요. 제가 장담해요.' } },
    ['지나친다'] = { { 'mapper', '이런 기회 다시 없어요! …정말요?', face = 'flustered' }, cmd('refuse') },
  },
  buried = {
    ['상자를 연다'] = { N('지도의 표시와 바위 모양이 꼭 맞는다. 삽 끝에 쇠붙이가 걸린다.'), N('녹슨 금고 문이 열린다.'), MSG, cmd('gain') },
  },
  egg = {
    ['품고 간다'] = { N('알은 생각보다 따뜻하다. 안에서 무언가 톡, 하고 두드린다.'), cmd('take') },
    ['알을 판다'] = { N('지나가던 상단이 알을 보더니 값을 후하게 부른다.'), cmd('gain'), MSG },
  },
  hatch = {
    ['데려간다'] = { N('알껍데기가 갈라진다.'), { 'hatchling', '끼잇! 끼이잇!' }, cmd('take'), MSG },
  },
  treasury = {
    ['20골드를 맡긴다'] = { { 'lender', '현명하시군요. 몰트는 약속을 어긴 적이 없지요.', face = 'smile' }, N('고리대금업자가 영수증에 이름을 적어 건넨다.'), cmd('pay'),
      { 'lender', '때가 되면 이자까지 쳐서 돌려드리지요.' } },
    ['지나친다'] = { { 'lender', '돈은 굴려야 불어나는 법인데요. 아쉽군요.', face = 'serious' }, cmd('refuse') },
  },
  treasury_pay = {
    ['받는다'] = { { 'lender', '약속드린 대로입니다. 세어 보시지요.', face = 'smile' }, N('자루가 묵직하다.'), cmd('gain'), MSG },
  },
  lastlight = {
    ['함께 기도한다'] = { { 'pilgrim', '여기까지 온 것만으로도 장하지요.', face = 'smile' }, N('등불 아래에서 숨이 고르게 돌아온다.'), cmd('take'), MSG },
    ['등불을 받는다'] = { { 'pilgrim', '이 등불은 한 번은 꺼지지 않게 지켜 줄 거예요.', face = 'smile' }, cmd('take'), MSG },
  },
  rally = {
    ['동료를 부른다'] = { { 'bugler', '깃발이 보인다! 다들 모여라!', face = 'smile' }, N('나팔 소리를 따라 흩어졌던 병사 하나가 달려온다.'), cmd('take'), MSG },
    ['사기를 올린다'] = { { 'bugler', '같은 깃발 아래 선 자들이여, 고개를 들어라!', face = 'serious' }, N('나팔이 세 번 울리고 함성이 따라붙는다.'), cmd('gain'), MSG },
  },
  legend = {
    ['10골드를 낸다'] = { { 'master', '흠. 그 ★3, 아무나 못 만드는 물건이지.', face = 'serious' }, { 'master', '값은 받는다. 대신 제대로 만들어 주마.' }, cmd('pay'),
      N('망치 소리가 밤새 이어진다.') },
    ['무기를 손봐 달라고 한다'] = { { 'master', '날이 무뎌졌군. 이리 줘 봐.', face = 'serious' }, N('명장의 숫돌을 지나자 날이 달라진다.'), cmd('gain'), MSG },
  },
  collector = {
    ['보물을 판다'] = { { 'collector', '오오, 이건 진품이군요! 값은 넉넉히 쳐 드리지요.', face = 'smile' }, MSG, cmd('gain') },
    ['보물을 바꾼다'] = { { 'collector', '바꾸자고요? 좋습니다. 제 진열장에서 고르시지요.', face = 'smile' }, MSG, cmd('take') },
    ['지나친다'] = { { 'collector', '아깝군요… 마음이 바뀌면 언제든.', face = 'flustered' }, cmd('refuse') },
  },
  lateforge = {
    ['생명 1을 바친다'] = { { 'librarian', '값을 올렸으니, 봉인을 풀겠노라.' }, N('마법진이 숨 하나를 삼키고, 책장 사이에서 상자 셋이 떠오른다.'), cmd('risk'), MSG },
    ['대기석 ★2를 바친다'] = { { 'librarian', '그 병사를 진 안으로.' }, MSG, cmd('loss'), { 'librarian', '대가는 치러졌다. 빛나는 것을 가져가라.' } },
    ['지나친다'] = { { 'librarian', '대가 없이 가져갈 것은 없노라.' }, cmd('refuse') },
  },
  blackblade = {
    ['칼날을 뽑는다'] = { N('칼자루를 쥐자 손바닥이 타는 듯 뜨겁다.'), cmd('risk'), MSG, N('사방에 불냄새가 번진다. 무언가 깨어났다.') },
    ['칼자루 보석만 뗀다'] = { N('보석을 떼어 내자 칼날의 빛이 조금 죽는다.'), cmd('gain'), MSG },
  },
  guardian = {
    ['시험을 받는다'] = { { 'guardian', '문을 넘으려는 자, 힘을 증명하라.' }, N('짧고 무거운 싸움이 지나간다.'), { 'guardian', '인정한다. 이 문의 전사 하나를 데려가라.' }, MSG },
    ['길을 묻는다'] = { { 'guardian', '길은 하나다. 앞으로.' }, cmd('take'), MSG },
  },
  oracle = {
    ['8골드를 낸다'] = { { 'stargazer', '오늘 밤은 별이 유난히 밝지요.', face = 'smile' }, { 'stargazer', '이 셋 가운데 하나가 당신 별이에요.' }, cmd('pay') },
    ['별만 본다'] = { { 'stargazer', '보기만 해도 길은 조금 보이지요.', face = 'smile' }, cmd('gain'), MSG },
  },
  tavern = {
    ['5골드로 한 잔 산다'] = { { 'captain', '하하! 술값 내는 놈은 언제나 환영이라고!', face = 'smile' }, N('무용담이 밤늦도록 이어진다. 들을 만한 이야기가 꽤 있다.'), cmd('pay'), MSG },
    ['팔씨름에 5골드를 건다'] = {
      win = { { 'captain', '팔씨름? 좋지! 걸어!', face = 'smile' }, N('탁자가 삐걱인다. 한참을 버티다가, 대장의 팔이 넘어간다.'), { 'captain', '…이런. 졌다! 가져가라고!', face = 'serious' }, cmd('gain'), MSG },
      lose = { { 'captain', '팔씨름? 좋지! 걸어!', face = 'smile' }, N('탁자가 삐걱인다. 버텨 보지만 팔이 천천히 넘어간다.'), { 'captain', '하하! 술값 고맙다!', face = 'smile' }, cmd('loss'), MSG },
    },
    ['지나친다'] = { { 'captain', '뭐야, 그냥 가? 재미없긴.', face = 'serious' }, cmd('refuse') },
  },
}

-- 장면 하나: info = run.eventPick이 돌려준 { id, label, out, msg }. 장면 데이터가 없으면 nil
function M.build(s, info, ev)
  local per = M.S[info.id]
  local src = per and per[info.label]
  if src and not src[1] then src = src[info.out or ''] end
  if not src then return nil end
  local who = s.cmd and M.REACT[s.cmd] and s.cmd or 'rian'
  local k = (#info.id + #info.label + s.round) % 2 + 1 -- 반응 두 줄 중 하나 (판마다 고르게, 난수 없이)
  local lines = {}
  for _, l in ipairs(src) do
    if l[1] == 'cmd' then
      local r = M.REACT[who][l.react]
      lines[#lines + 1] = { who, r[k] or r[1], face = FACE[l.react] }
    elseif l[2] == '$msg' then
      if info.msg and info.msg ~= '' then lines[#lines + 1] = { l[1], info.msg, face = l.face } end
    else
      lines[#lines + 1] = l
    end
  end
  return { bg = ev and ('ev_' .. ev.id) or 'room_rest', music = false, left = who, hold = true, lines = lines }
end

return M
