# App Store Connect 등록 안내 (구현사항 270)
> 앱: 팹팹 디펜스 / 번들 ID `com.factoryjam.fabfabdefense` / 버전 1.0.0 (iOS 프리셋 `short_version`) / 아이폰 + 아이패드 (`targeted_device_family=2`)
> Play 쪽 문구(`listing_{ko,en,ja}.md`)·설문(`play_console_guide.md`)과 같은 내용·같은 톤을 애플 칸에 맞췄다. ☐ 칸은 직접 해야 하는 일.
> 각 언어 절의 `###` 아래 본문만 그대로 복사한다. 글자 수 검사: `python3 01_src/client/tools/check_store.py`

## 0. 공통 (모든 언어)

### 앱 정보 (일반 → 앱 정보)

| 칸 | 값 | 비고 |
|---|---|---|
| 기본 언어 | **영어(미국)** | 현지화: 한국어·일본어 추가. 현지화가 없는 나라는 영어로 보인다 (개발자 결정 2026-10-03) |
| 번들 ID | `com.factoryjam.fabfabdefense` | 처음 앱 만들 때 고른다. 안드로이드 패키지와 같다 |
| SKU | `fabfabdefense` | 아무 값이나 되지만 바꿀 수 없다 |
| 카테고리 | 주: **게임**, 하위: **전략**, **캐주얼** | 게임은 하위 카테고리 둘까지. 부: (비움 또는 엔터테인먼트) |
| 콘텐츠 권한 | **예, 제3자 콘텐츠 있음 + "필요한 권리 보유" 체크** | AdMob 광고(다른 회사 콘텐츠)·오픈 라이선스 글꼴·Godot. 그림(PixelLab)·효과음(ElevenLabs)·배경음악(Suno 유료 플랜)은 상업 사용 권리 있음 — 출처는 앱 라이선스 화면 (2026-10-03 바꿈) |
| 연령 등급 | 아래 §0-1 | |

### 공통 주소·표기 (버전 페이지 → 언어마다 같은 값을 넣는다)

| 칸 | 값 |
|---|---|
| 지원 URL | `https://factoryjamgames.com` |
| 마케팅 URL | `https://factoryjamgames.com` |
| 개인정보처리방침 URL (앱 개인정보 보호) | `https://factoryjamgames.com/privacy/` |
| 저작권 | `2026 FactoryJam` (ASC가 앞에 ©를 붙인다. 사업자 상호 팩토리잼(FactoryJam), 사이트 아래 `© 2026 factoryjam`) |
| 가격 | **무료** (가격 및 사용 가능 여부 → 0원(무료)) |
| 사용 가능 국가 | 모든 국가에서 **중국 본토**(판호·ICP 비안 없음)·**베트남**(게임 라이선스 G1 없음)·**벨기에·네덜란드**(유료 전리품 상자 규제) 빼기. 홍콩·마카오·대만은 그대로. Play 콘솔(프로덕션 → 국가/지역)도 같게 (개발자 결정 2026-10-03) |
| 사용권 계약 (EULA) | 애플 표준 EULA 그대로 (우리 약관은 `https://factoryjamgames.com/terms/`) |

- 주소는 `tools/publish_site.sh`가 올리는 사이트다: `/`(소개) `/privacy/` `/terms/` `/refund/` `/delete/` (CNAME `factoryjamgames.com`).
- 앱 개인정보 보호(영양 성분 라벨) 답은 `data_safety_answers.md` §2. **추적 = 아니요** (ATT 없음, 264 §9 D6).

### 0-1. 연령 등급 설문 (2025 새 설문 — 7단계)

**1단계 특징 (Features)** — 앱 내 제어 (In-App Controls)·제공 기능 (Capabilities)

| 질문 | 답 | 근거 |
|---|---|---|
| 자녀 보호 기능 (Parental Controls) | 아니요 | |
| 연령 확인 (Age Assurance) | 아니요 | |
| 제한 없는 웹 액세스 (Unrestricted Web Access) | 아니요 | 앱 안 브라우저 없음. 약관·방침·환불은 외부 브라우저로 연다 (`OS.shell_open`) |
| 사용자 생성 콘텐츠 (User-Generated Content) | 아니요 | 글·그림 올리기 없음. 닉네임은 서버가 정해진 단어 목록에서 무작위로 정하고, 바꿀 때도 목록에서만 고른다(글 입력 없음, 272) — 사용자가 만든 콘텐츠가 아니다 |
| 소셜 미디어 (Social Media) | 아니요 | |
| 메시지 및 채팅 (Messaging and Chat) | 아니요 | 정해진 이모트(그림)만 주고받는다. 자유 채팅 없음 (`02_협동` §3) |
| 광고 (Advertising) | **예** | AdMob 보상형 광고 — 사용자가 고를 때만 (264) |

**2단계 성숙한 주제 (Mature Themes)**: 욕설 또는 저속한 유머 없음 · 공포 테마 없음 · 술·담배·약물 사용 또는 언급 없음 ("도핑재료"는 반도체 공정 용어)

**3단계 의료 또는 웰니스 (Medical or Wellness)**: 의료 또는 치료 정보 없음 · 건강 또는 웰니스 주제 아니요

**4단계 성적 내용 또는 노출 (Sexuality or Nudity)**: 성인/선정적 주제 없음 · 성적 콘텐츠 또는 노출 없음 · 노골적인 성적 콘텐츠 없음

**5단계 폭력 (Violence)**

| 질문 | 답 | 근거 |
|---|---|---|
| 만화 또는 판타지 폭력 | **빈번함** | 귀여운 도트 기계(광석·부품)가 적 로봇을 쏴서 부수는 것이 게임 내내 나온다. 피·사실적 표현 없음 |
| 사실적 폭력 | 없음 | |
| 장기간·노골적·가학적 사실 폭력 | 없음 | |
| 총기 또는 기타 무기 | 없음 | 무기를 든 사람이 아니라 부품이 빛·구슬을 쏜다 |

**6단계 확률 기반 활동 (Chance-Based Activities)**

| 질문 | 답 | 근거 |
|---|---|---|
| 도박 (Gambling, 실제 돈) | 아니요 | |
| 모의 도박 (Simulated Gambling) | **없음** | 슬롯은 판 안 코인을 내고 유닛 셋 중 하나를 고르는 소환이다. 코인을 걸어 코인을 따는 구조가 아니다 (Play IARC "도박 모사 = 아니요"와 같다) |
| 콘테스트 (Contests) | 아니요 | |
| 전리품 상자 (Loot Boxes) | **예** | 다이아로 여는 상자. 확률은 상점의 "확률" 버튼에 공개 (`03_성장_수익화` §4) |

**7단계 결과**: 계산된 등급 확인, 나라별 등급 칸(한국 등)은 기본값 그대로.

- 예상 등급: **9+** (만화 폭력 빈번).
- Play IARC 답(`play_console_guide.md` §3)과 같은 사실이다. 애플 설문에는 "도박 테마(그림)" 질문이 없다.
- 단계 구성 출처: Apple "Age ratings values and definitions" (2026-10-03 확인).

### 0-2. 앱 심사 정보 (버전 페이지 → 앱 심사 정보)

| 칸 | 값 |
|---|---|
| 로그인 필요 | **체크 안 함** (게스트로 모든 기능을 쓴다. 데모 계정 필요 없음) |
| 연락처 | 이름 김태우 / 이메일 `rlaxodn5235@gmail.com` / ☐ 전화번호(국가 번호 포함 +82 …) |
| 첨부 파일 | (없음) |

**메모** (영어로 그대로 붙여 넣는다):

```
Thank you for reviewing FabFab Defense.

Sign-in: No account is needed. On first launch tap "Play as guest" (Sign in with Apple and Google are optional and only used to continue progress on another device). All features are available to guests.

Gameplay: Lobby > Battle tab. "Start Co-op!" matches you with another online player; if no one is available, tap "Solo" (or "Start solo" on the matching screen) to play the full game alone.

Rewarded ads: The game uses optional rewarded ads only (Google AdMob). Ads are shown only when the user taps a "Watch ad" button (e.g. Shop > Free rewards, Result screen > "Watch ad: Double Rewards"). There are no interstitial or banner ads, and we do not track users (no ATT prompt, no IDFA). The "Skip Ads" in-app purchase grants those rewards without watching an ad.

Loot boxes: Boxes are opened with diamonds (in-game currency). The odds for every box and the Starter Pack are shown in the game: Shop tab > "Odds" button next to each item.

Restore purchases: Lobby > gear icon (top right) > Settings > "Restore purchases".

Account deletion: Lobby > gear icon (top right) > Settings > "Delete account" (confirm twice). The account and its data are deleted on our server immediately. A web request page is also available at https://factoryjamgames.com/delete/

Terms, Privacy Policy and Refund Policy are linked in Settings and open in the external browser.

Contact: rlaxodn5235@gmail.com
```

### 0-3. 앱 내 구입 (기능 → 앱 내 구입)

- 상품 8개(215 §2-2 id 그대로) — 상품마다 **심사용 스크린샷**은 `01_src/store/iap_review/<상품 id>.png` (영어, 1242×2688 — 애플은 아이폰 스크린샷 크기만 받는다. 1080×1920 그림을 폭에 맞춰 키우고 위아래를 짙은 색으로 채웠다, 2026-10-03):
  `starter_pack`, `diamonds_s`, `diamonds_m`, `diamonds_l`, `diamonds_xl`, `diamonds_xxl`, `ad_free`(비소모성), `pass_premium`.
- ☐ 첫 버전 제출 때 버전 페이지의 **"앱 내 구입 및 구독"** 칸에서 8개를 모두 골라 함께 심사에 넣는다 (첫 상품은 앱 버전과 같이 내야 한다).

- 상품 이미지(1024×1024, 앱 스토어 프로모션용): `01_src/store/iap_icons/<상품 id>.png` — 상점 그림(64px)을 13배 정수 확대해 크림 그라데이션 위에 놓았다. 2026-10-03 API로 8개 올림.

### 0-4. 스크린샷 (버전 페이지 → 미리 보기 및 스크린샷, 언어마다)

| 기기 칸 | 크기 | 파일 |
|---|---|---|
| iPhone 6.5" 디스플레이 | 1242×2688 (개발자 요청 2026-10-03) | `screens_ios/iphone/<lang>/01_title.png` … `05_shop.png` |
| iPad 13" 디스플레이 | 2064×2752 | `screens_ios/ipad/<lang>/01_title.png` … `05_shop.png` |

- 올리기 (2026-11-21~): `tools/.venv/bin/python tools/asc.py shots <버전> --apply` — 아이폰 6.5"는 꾸민 스크린샷 `screens_ios/iphone_deco/`, 아이패드 13"는 `screens_ios/ipad/`. 글·이름·부제는 `asc.py prepare <버전> --apply`가 이 문서에서 읽어 올린다, 제출은 `asc.py submit <버전> --apply` (사용자 확인 뒤).
- 다시 만들기: `01_src/client/tools/store_screens.sh --ios [ko en ja]` (270 §3). 작은 기기 칸(6.5"·11" 등)은 애플이 큰 칸에서 줄여 쓰므로 비워 둔다.
- 아이패드: 게임은 9:16을 높이에 맞추고 좌우가 여백이다. 스크린샷은 게임 화면(1548×2752)을 가운데 두고 양옆을 같은 그림을 흐리게 늘려 채웠다.
- 순서: 타이틀 → 로비 전투 탭 → 판 → 유닛 상세 → 상점. (꾸민 스크린샷 순서는 `make_play_screens.py` ORDER — 2026-11-18부터 슬롯 먼저, 협동 맨 끝)
- 앱 아이콘은 빌드에 들어 있다 (따로 올리지 않는다).

---

## ko — 한국어

### 이름
팹팹 랜덤디펜스

### 부제
뽑고 합쳐 키우는 반도체 디펜스

### 프로모션 텍스트
광석 친구를 뽑고 레시피로 합쳐 게이밍 PC까지 키워 보세요! 매일 바뀌는 오늘의 도전 순위표에서 겨뤄 보세요.

### 설명
광석과 부품이 살아 움직이는 반도체 공장에 적 로봇이 몰려옵니다!
슬롯으로 뽑고, 합쳐서 키우고, 50웨이브를 막아 내세요.

■ 뽑고 합치는 랜덤 디펜스
• 슬롯을 돌려 구리·실리콘·금 같은 원소 친구를 뽑아요.
• 레시피북을 보며 조합하면 트랜지스터 → CPU → 게이밍 PC까지 점점 강해집니다.
• 등급은 커먼부터 전설까지 다섯 단계, 유닛은 34종이에요.
• 로그인 없이 바로 시작. 한 손으로 즐기는 세로 화면.

■ 50웨이브, 보스를 쓰러뜨려라
• 10·20·30·40·50웨이브마다 보스가 나타나요. 제한 시간 안에 모두 쓰러뜨려야 합니다.
• 5웨이브마다 처음 돌파하면 다이아와 유닛 카드를 드려요.
• 졌다면? 마지막으로 잡은 보스 다음 웨이브부터 한 번 더 도전할 수 있어요.
• 2배속이면 끝까지 약 12분. 짧게 즐기기 좋아요.

■ 매일 바뀌는 오늘의 도전
• 하루 한 번 바뀌는 규칙으로 모두 같은 조건에서 겨뤄요.
• 순위표에서 오늘 누가 가장 멀리 갔는지 확인해 보세요. 첫 판은 무료!

■ 키우는 재미
• 유닛을 강화하면 8레벨에 새 스킬이 열리고, 전설 유닛은 16레벨에 각성 스킬까지!
• 설비를 올려 더 많은 적을 버틸 수 있어요.

■ 친구와 둘이 협동도
• 방 코드로 친구를 불러 위아래로 이어진 8자 맵을 나눠 지켜요.
• 처치 보상은 두 사람 모두 받아요. 막타 경쟁 없이 마음 편히 협동하세요.

■ 부담 없이
• 무료로 즐기는 게임이에요. 다이아 등 일부 아이템은 앱 내 구입로 살 수 있어요.
• 상자 확률은 게임 안 "확률" 버튼에서 확인할 수 있어요.
• 강제 광고는 없어요. 원할 때 골라 보는 보상형 광고뿐이고, "광고 건너뛰기"면 광고 없이 보상을 받아요.
• 계정을 연결하면 다른 기기에서도 이어서 할 수 있어요.

귀여운 도트 그래픽의 반도체 공장 디펜스.
지금 팹팹 랜덤디펜스에서 공장을 지켜 보세요!

### 키워드
랜덤,디펜스,타워,TD,합성,조합,뽑기,키우기,육성,반도체,공장,도트,픽셀,전략,캐주얼,슬롯,유닛,보스,웨이브,친구,협동,순위표

### 이 버전의 새로운 기능
1.0.10 업데이트
• 게임 이름이 「팹팹 랜덤디펜스」로 바뀌었어요
• 튜토리얼이 쉬워졌어요! 혼자 하기 맵에서 다섯 단계로 짧게 배워요
• 강화와 카운터는 판에서 필요할 때 알려 드려요
• 알림을 켜면 오늘의 도전이 열릴 때 알려 드려요 (밤에는 보내지 않아요, 설정에서 끄고 켤 수 있어요)
• 자잘한 개선
• 불편한 점이나 버그는 rlaxodn5235@gmail.com 으로 알려 주세요

---

## en — English (U.S.) (기본 언어)

### 이름
FabFab Random Defense

### 부제
Spin, merge & grow chip pals

### 프로모션 텍스트
Spin for element buddies, merge them by recipe and grow all the way to a Gaming PC! New Daily Challenge rules and a leaderboard every day.

### 설명
Enemy robots are storming a semiconductor factory where ores and parts come to life!
Spin, merge, grow — and hold the line for 50 waves.

■ Spin & merge random defense
• Spin the slot to summon element buddies like Copper, Silicon and Gold.
• Follow the recipe book to combine them: Transistor → CPU → Gaming PC!
• 34 units across five grades, from Common to Legendary.
• No login screen — jump right in. One-handed portrait play.

■ 50 waves, epic bosses
• Bosses appear on waves 10, 20, 30, 40 and 50. Defeat them all before time runs out!
• Every 5 waves, your first clear earns diamonds and unit cards.
• Lost? Retry once from the wave after the last boss you beat.
• A full run takes about 12 minutes at 2x speed — perfect for a quick session.

■ A new Daily Challenge every day
• Fresh rules each day, the same conditions for everyone.
• Climb the leaderboard and see who got furthest today. First run is free!

■ Level up your crew
• Upgrade units to unlock a new skill at level 8 — Legendary units awaken a second skill at level 16!
• Upgrade your equipment to hold back even bigger waves.

■ Team up with a friend
• Share a room code and split a figure-8 map with a friend.
• Both players get every kill reward — no last-hit racing, just teamwork.

■ Play your way
• Free to play. Some items, such as diamonds, can be bought with in-app purchases.
• Box drop rates are shown in the game under "Odds".
• No forced ads — only optional rewarded ads you choose to watch. "Skip Ads" gives the rewards without ads.
• Link your account to continue on another device.

A cute pixel-art defense set in a chip factory.
Defend the fab in FabFab Random Defense!

### 키워드
tower,TD,merge,strategy,pixel,chip,factory,casual,boss,waves,slot,leaderboard,daily,coop,friends

### 이 버전의 새로운 기능
Version 1.0.10
• The game is now called FabFab Random Defense
• A simpler tutorial! Learn in five short steps on the solo map
• Upgrades and the counter are explained in-game when you need them
• Turn on notifications to hear when the Daily Challenge opens (never at night; change it in Settings)
• Minor improvements
• Bugs and feedback: rlaxodn5235@gmail.com

---

## ja — 日本語

### 이름
ファブファブ ランダムディフェンス

### 부제
引いて合成、半導体を育てよう

### 프로모션 텍스트
スロットで元素の仲間を引いて、レシピで合成してゲーミングPCまで育てよう！毎日変わるデイリーチャレンジのランキングで競おう。

### 설명
鉱石やパーツが動き出す半導体工場に、敵ロボットが押し寄せてきた！
スロットで引いて、合成して育てて、50ウェーブを守り抜こう。

■ 引いて合成するランダムディフェンス
• スロットを回して、銅・シリコン・金などの元素の仲間を召喚。
• レシピブックを見ながら合成すると、トランジスタ → CPU → ゲーミングPCへと強くなります。
• レア度はコモンからレジェンドまで5段階、ユニットは全34種。
• ログインなしですぐ開始。片手で遊べる縦画面。

■ 全50ウェーブ、ボスを倒せ
• 10・20・30・40・50ウェーブにボスが登場。制限時間内にすべて倒そう！
• 5ウェーブごとに、初めて突破するとダイヤとユニットカードをプレゼント。
• 負けても、最後に倒したボスの次のウェーブから1回だけ再挑戦できます。
• 2倍速なら最後まで約12分。すきま時間にぴったり。

■ 毎日変わるデイリーチャレンジ
• 毎日変わるルールで、全員同じ条件で競います。
• ランキングで今日いちばん先まで進んだのは誰かチェック。1回目は無料！

■ 育てる楽しさ
• ユニットを強化するとLv8で新スキルが解放。レジェンドはLv16で覚醒スキルも！
• 設備を強化して、もっと多くの敵に耐えよう。

■ フレンドとふたりで協力も
• ルームコードでフレンドを呼んで、8の字マップを分担して守ろう。
• 撃破報酬はふたりとも獲得。ラストヒットの取り合いなしで気楽に協力できます。

■ 気軽に遊べる
• 基本プレイ無料。ダイヤなど一部のアイテムはアプリ内購入で購入できます。
• ボックスの確率はゲーム内の「確率」で確認できます。
• 強制広告はありません。広告は見たいときに選んで見るリワード広告だけ。「広告スキップ」なら広告なしで報酬を受け取れます。
• アカウントを連携すると、別の端末でも続きから遊べます。

かわいいドット絵の、半導体工場ディフェンス。
ファブファブ ランダムディフェンスで工場を守ろう！

### 키워드
タワー,防衛,ディフェンス,ランダム,合成,育成,放置,半導体,工場,ドット,ピクセル,戦略,カジュアル,スロット,ユニット,ボス,ウェーブ,ランキング,協力,友達

### 이 버전의 새로운 기능
バージョン1.0.10
• ゲーム名が「ファブファブ ランダムディフェンス」になりました
• チュートリアルがかんたんに！ソロ用マップで5ステップで覚えられます
• 強化とカウンターはプレイ中に必要なときにご案内します
• 通知をオンにすると、デイリーチャレンジの開始をお知らせします（夜は送りません。設定で切り替え可能）
• 細かな改善
• 不具合やご意見は rlaxodn5235@gmail.com まで

---

## 글자 수 (python으로 센 값, `check_store.py`가 다시 본다)

| 칸 | 한도 | ko | en | ja |
|---|---|---|---|---|
| 이름 | 30 | 14 | 24 | 17 |
| 부제 | 30 | 17 | 29 | 11 |
| 프로모션 텍스트 | 170 | 70 | 141 | 68 |
| 설명 | 4000 | 855 | 1522 | 765 |
| 키워드 | 100 | 66 | 98 | 83 |
| 이 버전의 새로운 기능 | 4000 | 125 | 197 | 135 |

- 키워드는 애플 기준 100자(쉼표 포함). 이름에 있는 단어(FabFab·Random·Defense)는 애플이 이름에서 이미 색인하므로 넣지 않았다. ko·ja 이름은 "랜덤디펜스"·"ランダムディフェンス"가 붙어 있어 쪼갠 낱말(랜덤·디펜스 / ランダム·ディフェンス)은 키워드에 넣었다 (2026-11-18 이름 변경).
- 고치면 `python3 01_src/client/tools/check_store.py --counts`로 이 표를 다시 만든다.

## 막힐 수 있는 것

- **첫 버전에는 "이 버전의 새로운 기능" 칸이 없다** (1.0 첫 제출은 칸이 안 보인다). 위 문구는 다음 버전부터 쓰거나 버린다.
- **이름이 이미 쓰이고 있으면** 앱 이름을 저장할 때 거절된다. 그때는 부제를 쓰지 않은 다른 꼬리(예: "팹팹 디펜스 - 협동 TD")로 바꾸고 이 파일·`check_store.py`를 고친다.
- **다른 플랫폼 언급 금지 (지침 2.3.10)**: 설명·키워드·스크린샷에 "구글·Google·안드로이드·Play"를 넣지 않았다 (`check_store.py`가 본다). 앱 안 "구글로 시작" 버튼은 기능이라 괜찮다 (애플 로그인을 함께 보이므로 4.8 충족).
- **앱 내 구입은 첫 버전과 함께 제출**해야 한다 (§0-3). 따로 내면 "Developer Action Needed"로 멈춘다. 유료 앱 계약(사업자·은행·세금)이 "활성"이어야 상품 상태가 "제출 준비 완료"가 된다.
- **연령 등급 9+와 전리품 상자**: 일부 나라(예: 벨기에·네덜란드)는 유료 전리품 상자 규제가 있다 — 가격 및 사용 가능 여부에서 그 나라를 빼야 할지 개발자가 정한다 (지금은 모든 국가).
- **수출 규정 준수**: 빌드 업로드 뒤 "암호화 사용" 질문 — `wss://`(표준 HTTPS/TLS)만 쓰므로 "면제되는 암호화만 사용"(예외 해당) 답. `Info.plist`에 `ITSAppUsesNonExemptEncryption=NO`가 없으면 빌드마다 묻는다.
- **알림 V2 URL**(환불 회수, 246 §8-2)은 앱 정보 → App Store 서버 알림에 넣는다.
- 아이패드 스크린샷은 실제 기기 화면(좌우 검은 여백) 대신 흐린 배경으로 채웠다. 심사가 "기기와 다르다"고 하면 `PAD_TO` 없이 1548×2752 캡처를 검은 띠로 채워 다시 올린다.
