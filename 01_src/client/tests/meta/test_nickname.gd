extends GutTest
## 구현사항 272 §1·§2·§4-1: 단어 조합 닉네임

## 지금 목록의 ko 글자 순서 (272 §1 순서 고정). 인덱스가 저장 값이라 앞부분은 바뀌면 안 된다 — 새 단어는 뒤에만.
## 단어를 더하면 이 목록 뒤에도 더한다 (앞부분 비교는 그대로 통과한다)
const ADJ_KO := [
	"반짝이는", "용감한", "씩씩한", "날쌘", "든든한", "똑똑한", "귀여운", "따끈한", "시원한", "행복한", "신난", "졸린", "수줍은", "꼼꼼한", "부지런한",
	"동글동글한", "말랑한", "튼튼한", "빛나는", "재빠른", "상냥한", "명랑한", "느긋한", "작은", "커다란", "새로운", "정밀한", "깔끔한", "푸른", "붉은",
	"노란", "초록빛", "보랏빛", "하얀", "은빛", "금빛", "무지갯빛", "별빛", "달빛", "햇살 가득한", "바삭한", "포근한", "점프하는", "노래하는", "춤추는",
	"웃는", "꿈꾸는", "하늘을 나는", "달리는", "구르는", "윙윙대는", "회전하는", "찌릿한", "고요한", "차분한", "희망찬", "멋진", "굉장한", "최고의", "전설의",
	"신비한", "투명한", "무적의", "친절한", "다정한", "활기찬", "영리한", "박식한", "듬직한", "상큼한",
]
const NOUN_KO := [
	"구리", "실리콘", "텅스텐", "인듐", "게르마늄", "금", "웨이퍼", "합금", "기판", "전선", "트랜지스터", "저항", "커패시터", "다이오드", "칩", "회로판",
	"CPU", "GPU", "RAM", "SSD", "메인보드", "PSU", "게이밍PC", "서버", "슈퍼컴", "스마트폰", "드론", "냉각기", "볼트", "톱니", "스프링",
	"배터리", "전구", "LED", "센서", "모터", "안테나", "케이블", "스위치", "버튼", "키보드", "마우스", "모니터", "로봇", "컨베이어", "렌즈", "레이저",
	"크리스털", "석영", "자석", "코일", "퓨즈", "플러그", "소켓", "팬", "방열판", "프로세서", "메모리", "핀", "칩셋", "픽셀", "비트", "바이트", "큐비트",
	"태양전지", "바퀴", "램프",
]


func test_lists_long_enough_and_filled() -> void:
	assert_gte(Nickname.adj_count(), 60)
	assert_gte(Nickname.noun_count(), 60)
	for kind: String in ["adjectives", "nouns"]:
		for w: Dictionary in Nickname.words()[kind]:
			for l: String in Nickname.LANGS:
				assert_true(str(w.get(l, "")).strip_edges() != "", "%s %s" % [kind, w])


func test_order_frozen() -> void:
	assert_gte(Nickname.adj_count(), ADJ_KO.size(), "목록은 줄지 않는다")
	assert_gte(Nickname.noun_count(), NOUN_KO.size())
	for i in ADJ_KO.size():
		assert_eq(Nickname.word("a", i, "ko"), ADJ_KO[i], "형용사 %d 순서" % i)
	for i in NOUN_KO.size():
		assert_eq(Nickname.word("n", i, "ko"), NOUN_KO[i], "명사 %d 순서" % i)


func test_no_duplicates_per_language() -> void:
	for kind: String in ["adjectives", "nouns"]:
		for l: String in Nickname.LANGS:
			var seen := {}
			for w: Dictionary in Nickname.words()[kind]:
				assert_false(seen.has(w[l]), "%s %s 겹침: %s" % [kind, l, w[l]])
				seen[w[l]] = true


func test_format_per_language() -> void:
	var nick := {"a": 0, "n": 0, "num": 482}
	assert_eq(Nickname.name_text(nick, "ko"), "반짝이는 구리")
	assert_eq(Nickname.name_text(nick, "en"), "Shiny Copper")
	assert_eq(Nickname.name_text(nick, "ja"), "キラキラの銅", "ja는 붙여 쓴다")
	assert_eq(Nickname.num_text(nick), "#0482")
	assert_eq(Nickname.full_text(nick, "ko"), "반짝이는 구리 #0482")
	assert_eq(Nickname.full_text({"a": 1, "n": 1, "num": 9999}, "en"), "Brave Silicon #9999")
	assert_eq(Nickname.full_text({}), "")


func test_lang_choice() -> void:
	assert_eq(Nickname.lang("ko_KR"), "ko")
	assert_eq(Nickname.lang("ja"), "ja")
	assert_eq(Nickname.lang("en_US"), "en")
	assert_eq(Nickname.lang("fr"), "en", "그 밖은 영어")


func test_unknown_index_shows_unknown_word_and_number() -> void:
	var nick := {"a": Nickname.adj_count() + 5, "n": 0, "num": 7}
	assert_eq(Nickname.name_text(nick, "ko"), tr("NICK_UNKNOWN"), "새 서버 단어를 옛 앱이 받음")
	assert_eq(Nickname.num_text(nick), "#0007")
	assert_false(Nickname.valid(nick))
	assert_false(Nickname.parse(nick).is_empty(), "형태는 맞다 (받아 둔다)")


func test_parse_shape() -> void:
	assert_eq(Nickname.parse({"a": 1.0, "n": 2.0, "num": 3.0}), {"a": 1, "n": 2, "num": 3}, "JSON 수는 float")
	for bad: Variant in [null, 3, "x", {}, {"a": 1, "n": 2}, {"a": -1, "n": 0, "num": 0}, {"a": 0, "n": 0, "num": 10000},
			{"a": 0.5, "n": 0, "num": 0}, {"a": "1", "n": 0, "num": 0}]:
		assert_eq(Nickname.parse(bad), {}, str(bad))


func test_valid_range() -> void:
	assert_true(Nickname.valid({"a": 0, "n": 0, "num": 0}))
	assert_true(Nickname.valid({"a": Nickname.adj_count() - 1, "n": Nickname.noun_count() - 1, "num": 9999}))
	assert_false(Nickname.valid({"a": 0, "n": Nickname.noun_count(), "num": 0}))


func test_random_and_reroll() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 300:
		assert_true(Nickname.valid(Nickname.random(rng)))
	var nick := {"a": 3, "n": 4, "num": 482}
	for i in 100:
		var r := Nickname.reroll(nick, rng)
		assert_true(Nickname.valid(r))
		assert_eq(r["num"], 482, "번호는 그대로")
		assert_true(r["a"] != 3 or r["n"] != 4, "다른 조합")


func test_parse_names() -> void:
	assert_eq(Nickname.parse_names(null), [{}, {}])
	assert_eq(Nickname.parse_names([{"a": 1, "n": 1, "num": 1}]), [{"a": 1, "n": 1, "num": 1}, {}])


## 272 §5: 단어 파일은 판 데이터 해시 밖 (게임 로직 버전이 그대로)
func test_not_in_data_hash() -> void:
	for f: String in DataFiles.FILES.values():
		assert_false(f.contains("nickname"), f)
