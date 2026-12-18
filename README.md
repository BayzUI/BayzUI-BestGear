# BayzUI - Best Gear (`BayzUI-BestGear`)

## CurseForge

- **Project ID / 프로젝트 ID:** `1728236`
- **Project page / 프로젝트 페이지:** [BayzUI-BestGear](https://www.curseforge.com/wow/addons/bayzui-best-gear)

**[한국어](#한국어) · [English](#english)**

WoW Forever (`Interface: 16001`) · `/bzgear`

---

## 한국어

### 개요

내 직업과 레벨에서 **지금 입을 수 있는 가장 좋은 장비**를 부위별로 찾아 주고, 그 장비가 **어디서 나오는지**(던전·보스·드랍률 / 전문기술 제작 / 퀘스트 보상 / 상인 판매)까지 알려 주는 애드온입니다. 직업의 딜·힐·탱 역할을 **나란히 비교**할 수 있고, 지금 입은 장비보다 얼마나 좋은지(추정 점수 변화 %)도 보여 줍니다.

### 화면 미리보기

![추천 장비 미리보기 애니메이션](docs/images/demo_bestgear.gif)

![추천 장비 창](docs/images/ui_ko.png)

![BiS 기준 및 점수 상세](docs/images/criteria_ko.png)

![설정창](docs/images/settings_ko.png)

> 실제 게임 화면입니다(WoW Forever, 한국어 클라이언트). 캐릭터 · 다른 플레이어 이름과 채팅 내용은 가렸습니다.

### 설치

1. `BayzUI-BestGear` 폴더를 `Interface/AddOns/` 폴더에 넣습니다.
2. 캐릭터 선택 화면의 **애드온** 목록에서 켭니다.
3. `/bzgear` 또는 화면의 런처 아이콘(좌클릭)으로 추천 장비 창을 엽니다.

### 추천 장비 창 사용법

| 번호 | 부분 | 설명 |
|---|---|---|
| ① | 정렬 · BiS 기준 | 정렬은 **필터 ▼** 안에 있습니다. **추천순**(특성별 능력치 가치로 매긴 점수, 기본). 방어도·초당 공격력·힘·민첩성·체력·지능·정신력 등을 체크하면 **체크한 값의 합계가 큰 순서**로 정렬합니다. 옆의 **BiS 기준** 단추는 점수와 BiS를 정하는 방법(특성별 능력치 1점의 가치, 지금 적중과 상한)을 보여 줍니다. 창을 처음 열 때 한 번 뜨며 “다시 보지 않기”로 끌 수 있습니다. |
| ② | 요구 레벨 범위 | **필터 ▼** 안의 두 칸에 레벨을 넣고 **검색**(또는 Enter). **자동(현재-10)**은 “내 레벨-10 ~ 내 레벨”로 되돌리며, 레벨이 오르면 같이 올라갑니다. |
| ③ | 역할 열 · 단추 | 직업의 특성별 열(예: 징벌(딜) · 신성(힐) · 보호(탱))을 나란히 보여 줍니다. 오른쪽 위 **내 캐릭터 ▼**에서 다른 직업을 골라 미리 볼 수 있습니다(이때는 내 장비와 비교하지 않습니다. 목록에는 지금 보고 있는 직업이 `>` 표시와 금색으로 나옵니다). 정렬·직업 펼침 메뉴는 바깥을 누르면 닫힙니다. **아이템 검색**은 전체 아이템 검색 창을, **설정**은 설정창을 엽니다. |
| ④ | 부위(슬롯) 헤더 | 클릭하면 모든 역할 열에서 그 부위를 접거나 펼칩니다. 접힌 상태는 저장됩니다. |
| ⑤ | 추천 행 | 녹색 배경과 `▲ +%`는 **업그레이드**, 회색 `%`는 참고용, `BiS`(노랑)는 지금 범위에서 점수 1위(반지·장신구는 1·2위)이고 늘 보입니다. 이미 끼고 있으면 `착용 중`으로 나옵니다. 그 아래 `2위`·`3위`…는 대체품으로, 지금 장비보다 좋은 것만 나옵니다(“업그레이드만” 설정). 쓸 후보가 없는 부위는 지금 장비를 `착용 중`으로 보여 줍니다. 셋째 줄은 **요구 레벨 · 획득처**(던전 이름, `제작:대장기술`, `퀘스트:…`, `상인:…`, `월드 드랍`)입니다. |
| ⑥ | 행 툴팁 | 착용 장비 대비 변화, 추정 점수(이 아이템 / 착용 중)를 보여 줍니다. **우클릭**: BayzUI - Map Finder로 획득처(보스·퀘스트 `Q `·상인 `N `) 위치 검색 / **Shift+좌클릭**: 채팅 링크 / **Ctrl+좌클릭**: 착용 미리보기 |
| ⑦ | 아이템 툴팁 획득처 | 가방 · 보상 · 채팅 링크 장비 툴팁에 `BayzUI - Best Gear` 블록을 붙입니다: 역할별 BiS 여부, 획득처(드랍 · 퀘스트 · 상인 · 제작), 제작품이면 재료와 배우는 곳. **BayzUI - Tooltip**이 있으면 이 내용이 그쪽 블록 안에 함께 나옵니다. |
| ⑧ | 상태 줄 | 현재 요구 레벨 범위와 확인된 아이템 수. 오른쪽 아래 모서리를 끌어 창 높이를 바꿉니다. |

#### 그 밖의 기능

- **BiS 착용 보기** (추천 창의 **BiS 착용** 단추 또는 `/bzgear bis`): 캐릭터 창 모양으로 부위마다 BiS를 놓고, 가운데 내 캐릭터 모델에 입혀 보여 줍니다(끌어서 돌리기). 오른쪽에는 지금 장비와 비교한 능력치 변화와 점수 변화가 나옵니다. 부위 칸을 누르면 BiS·2위·3위…·지금 장비 중에서 고를 수 있고, 위쪽 탭으로 특성을 바꿉니다. 무기는 양손 무기와 한손+보조 중 점수가 높은 쪽으로 입힙니다.
- **점수 계산**: 특성마다 정한 60레벨 기준 능력치 가치를 지금 레벨의 게임 환산값(민첩성·지능 → 치명타, 등급 → %)과 내 전투력·주문력에 맞춰 씁니다. 적중·숙련·방어 숙련은 상한까지만 높게 치고, 그 부위에 지금 낀 장비의 적중은 빼고 계산합니다. 무기 초당 공격력은 주무기·보조·원거리에 따라 다르게 셉니다.
- **퀘스트 수락 레벨 검사**: 지금 레벨(또는 지정한 범위)에서 받을 수 없는 고레벨 퀘스트 보상은 후보에서 뺍니다.
- **세트 장비** (BiS 착용 보기): 착용할 수 있는 세트를 아이템 레벨 순으로 보고, 특성별 권장 세트만 골라 한 부위씩 또는 한꺼번에 입어 봅니다.
- **획득처 자동 기록**: 전리품, 퀘스트 보상, 상인 목록에서 기본 데이터에 없던 획득처를 배워 바로 추천과 툴팁에 반영합니다(`/bzgear 기록`, `/bzgear 내보내기`). 회색(잡동사니) 아이템은 기록하지 않고, 예전에 기록된 회색 아이템 항목은 자동으로 지웁니다. 전투 중에 기록되면 “획득처를 기록했습니다” 알림은 전투가 끝난 뒤 채팅에 나옵니다.
- **아이템 툴팁 확장**: 가방·보상·채팅 링크 아이템에 역할별 BiS 여부와 획득처를 덧붙입니다. 목록에 마우스를 올리면 착용 장비 비교 툴팁을 함께 띄웁니다.
- **전체 아이템 검색 창** (`/bzgear find 이름`): 이름, 드랍 보스, 요구 레벨, 품질, 획득처 종류, 착용 분류(무기·방어구·방패·성물·목걸이·반지·장신구 등)로 전체 데이터베이스를 찾습니다. 오른쪽 아래 모서리를 끌어 창 크기를 바꿀 수 있고(크기 저장), 배경 불투명도 막대가 있습니다.
- **가벼운 백그라운드 준비**: 아이템 목록은 창을 열거나 툴팁 표시가 필요할 때 조금씩 만들며, 전투 중에는 잠시 멈췄다가 전투가 끝나면 이어 갑니다.

### 필터 (추천 장비 창의 **필터 ▼**)

| 묶음 | 항목 | 기본값 |
|---|---|---|
| 요구 레벨 | 최소~최대 레벨, 검색, 자동(현재-10) | 자동 |
| 조건 | 업그레이드만 · 출처가 확인된 것만 · 다른 직업 전용 숨김 · 몹 레벨 제한(범위+8) | 켬 · 끔 · 켬 · 켬 |
| 방어구 재질 | 천 · 가죽 · 사슬 · 판금 중 추천과 검색에 넣을 재질 (직업마다 따로 저장) | 모두 켬 |
| 등급 | 하급·일반·고급·희귀·영웅·전설 | 고급·희귀·영웅 |
| 출처 | 제작템 · 퀘스트 보상 · 던전 · 공격대 · 월드 드랍(저확률) | 모두 켬 |
| 출처 | 출처 불명(신규): 획득처를 알 수 없는 신규 아이템 | 끔 |
| 출처 | 기준 드랍률: 이 확률(0~20%) 미만 드랍은 월드 드랍으로 분류 | 1% |
| 구매 조건 | 화폐 구매 · 평판 필요 | 켬 · 켬 |
| 정렬 · 표시 | 추천순 또는 고른 능력치 합계, 슬롯당 표시 개수(2~10) | 추천순 |

아직 열리지 않은 공격대의 장비는 추천과 검색에 나오지 않습니다.

### 설정창 (`/bzgear config`)

| 항목 | 설명 | 기본값 |
|---|---|---|
| 언어 | 상자를 누르고 목록에서 언어를 고릅니다. | 자동 |
| 아이템 툴팁에 획득처 표시 | 기본 툴팁에 드랍 보스·던전·BiS 정보 | 켬 |
| 착용 장비 비교 툴팁 자동 표시 | 목록에 마우스를 올리면 Shift 없이 착용 장비 비교창 표시. **BayzUI - Tooltip**이 있으면 그쪽의 “Shift 없이 착용 장비 비교” 설정을 따릅니다. | 켬 |
| 화면에 아이콘 표시 | 런처 아이콘 | 켬 |
| 획득처 자동 기록 | 루팅·상점에서 새 획득처 기록 | 켬 |
| 창 열기 버튼 | 추천 장비 창(/bzgear), 아이템 검색 창(/bzgear find) | - |
| 배경 불투명도 | 메인 창 배경 30~100% (5% 단위) | 92% |
| 창 위치 초기화 / 아이콘 복원 · 후원 | 메인 창 · 아이템 검색 창 · 설정창 위치와 검색 창 크기, 런처 아이콘 위치 초기화 | - |

### 명령어 (`/bzgear`, `/bgf`, `/bestgear`, `/내템`)

| 명령어 | 설명 |
|---|---|
| `/bzgear` | 추천 장비 창 열기/닫기 |
| `/bzgear config` (`설정`) | 설정창 |
| `/bzgear find 이름` (`검색 이름`) | 전체 아이템 검색 창 |
| `/bzgear 20-35` | 요구 레벨 범위 지정 |
| `/bzgear 제작` · `퀘스트` · `월드드랍` | 제작템 / 퀘스트 보상 / 저확률 월드 드랍 포함 켜기·끄기 (`craft` · `quest` · `worlddrop`) |
| `/bzgear 신규` | 출처 미확인 신규 아이템 포함 켜기·끄기 |
| `/bzgear 등급 녹청보` | 표시 품질 지정 (`하` `일` `녹` `청` `보` `주`, 또는 `quality green blue epic`) |
| `/bzgear 확률 1` (`chance 1`) | 월드 드랍 기준 드랍률(%) |
| `/bzgear 아이콘` (`icon`) | 런처 아이콘 보이기/숨기기 |
| `/bzgear 재검색` (`rescan`) | 신규 아이템 캐시 초기화 후 다시 탐색 |
| `/bzgear 기록` · `/bzgear 내보내기` | 자동 학습한 획득처 수 · 내보내기 창 |
| `/bzgear 슬롯` · `/bzgear 진단` · `/bzgear 왜 아이템ID` · `/bzgear 툴팁` | 슬롯별 요약 · 상태 진단 · 특정 아이템이 왜 빠졌는지 · 아이템 툴팁 진단 |
| `/bzgear 초기화` (`reset`) | 창(메인 · 검색 · 설정) 위치, 검색 창 크기, 아이콘 위치 초기화 |
| `/bzgear lang <auto\|ko\|en\|de\|fr\|es\|ru\|cn\|tw>` | 표시 언어 변경 |
| `/bzgear 도움말` (`help`) | 주요 명령어 목록 |

### 저장 데이터

- `BayzUI_BestGearDB`: 설정, 캐릭터별 레벨 범위, 접힌 부위, 창 위치, 검색 창 크기, 자동 학습한 획득처.

### 알아두면 좋은 점

- 점수는 직업·역할별 스탯 가중치로 계산한 **추정치**입니다. 최종 판단은 직접 하세요.
- 아이템 정보는 게임에서 받아오는 데 시간이 걸릴 수 있습니다. 상태 줄에 “불러오는 중”이 보이면 잠시 기다리세요.
- `BayzUI - Map Finder`가 설치되어 있어야 우클릭 위치 검색이 동작합니다.

### 다른 BayzUI 애드온과 함께 쓰기

- **BayzUI - Tooltip**: 장비 툴팁에 이 애드온의 획득처 블록이 나오면 BayzUI - Tooltip은 같은 아이템의 획득처 줄을 생략합니다(이쪽이 우선). 반대로 “Shift 없이 착용 장비 비교”는 BayzUI - Tooltip이 맡으며, 이 애드온의 해당 칸은 회색으로 바뀝니다.
- **BayzUI - Map Finder**: 우클릭으로 획득처 위치를 찾습니다.

<!-- bayzui-pad-share -->
### 게임패드
- 게임패드 UI를 켜면 BayzUI 창을 패드로 다룰 수 있습니다. 방향키로 이동, A(✕)로 누르기, X(□)로 오른쪽 클릭, LB/RB로 스크롤, B(○)로 닫기입니다. 창 아래에 연결된 패드 모양으로 키 안내가 나옵니다.
- 블리자드 창이 열려 있지 않을 때 **보기(Back) / Create 버튼**을 누르면 화면의 BayzUI 프레임(유틸리티 바, 퀘스트 목록 등)으로 이동합니다. 다시 누르거나 B를 누르면 돌아갑니다.
- 다른 버튼을 쓰려면 설정 > 단축키 > 애드온 > BayzUI > "게임패드: BayzUI 창으로 이동/돌아가기"에 지정합니다(BayzUI-MapFinder가 설치돼 있을 때).

### 기록 공유
- 모든 BayzUI 애드온이 함께 쓰는 기록 공유가 **기본으로 켜져 있습니다**. 직접 확인한 퀘스트 NPC, 희귀 몬스터 목격, 아이템 드롭, 채집 위치를 다른 BayzUI 사용자와 나눕니다.
- `/bzshare` 또는 `/공유`: `on` / `off` 켜기·끄기, `channel on` / `channel off` 서버 채널 사용, `status` 현재 상태와 기록 수.
- 같은 기록을 되풀이해 보내지 않고, 상대에게 없는 기록만 주고받습니다. `/bzshare` 창의 사람 탭에서 상대가 쓰는 공유 버전과 BayzUI 애드온 버전을 볼 수 있습니다.
- 게임 중에 받은 드롭 · 상점 · 퀘스트 보상 기록은 `/reload` 없이 장비 출처에 더해집니다(창이나 툴팁을 볼 때 1분에 한 번까지, 전투 중에는 끝난 뒤).

---

## English

### Overview

Best Gear Finder shows the **best gear you can wear right now** for your class and level, slot by slot, and tells you **where it comes from** (dungeon boss and drop chance / profession craft / quest reward / vendor). DPS, healing and tank roles are **compared side by side**, together with the estimated score change versus what you are wearing.

### Screenshots

![Best Gear preview animation](docs/images/demo_bestgear.gif)

![Gear window](docs/images/ui_en.png)

![Settings window](docs/images/settings_en.png)

> In-game screenshots with the addon set to English. The game client is Korean, so game text such as zone, item and spell names stays Korean. Character and player names and chat text are blurred.

### Installation

1. Copy the `BayzUI-BestGear` folder into `Interface/AddOns/`.
2. Enable it in the **AddOns** list on the character select screen.
3. Open the gear window with `/bzgear` or by left-clicking the on-screen launcher icon.

### Using the gear window

| No. | Part | Description |
|---|---|---|
| ① | Sort · BiS criteria | Sorting is inside **Filter ▼**. **Recommended** (score from per-spec stat worth, default). Tick armor, DPS, Strength, Agility, Stamina, Intellect, Spirit… to sort by **the sum of the ticked stats**. The **BiS criteria** button next to it shows how the score and BiS are worked out (each spec's worth per stat point, your hit against the cap). It opens once when you first open the window; tick “Don't show again” to stop that. |
| ② | Required-level range | Inside **Filter ▼**: enter two levels and press **Search** (or Enter). **Auto (Lv-10)** returns to “your level - 10 ~ your level” and follows you as you level. |
| ③ | Role columns · buttons | One column per spec (e.g. Retribution (DPS) · Holy (Heal) · Protection (Tank)). **My character ▼** previews other classes (no comparison with your gear in that mode; the class being shown is marked with `>` in gold). The sort and class drop-downs close when you click anywhere else. **Item search** opens the full item search, **Settings** the settings window. |
| ④ | Slot header | Click to collapse/expand that slot in every column. The state is saved. |
| ⑤ | Item row | Green background and `▲ +%` = **upgrade**, grey `%` = reference only, `BiS` (yellow) = top score in the current range (1st and 2nd for rings and trinkets), always listed; when you already wear it, it shows `Equipped`. Below it `#2`, `#3`… are alternatives, listed when better than what you wear (“upgrades only”). A slot with no candidates shows the item you wear as `Equipped`. The third line shows **required level · source** (dungeon, `Craft: Blacksmithing`, `Quest: …`, `Vendor: …`, `World drop`). |
| ⑥ | Row tooltip | Change versus equipped and estimated score (this item / equipped). **Right-click**: find the source (boss, quest `Q `, vendor `N `) with BayzUI - Map Finder / **Shift+left-click**: link in chat / **Ctrl+left-click**: dress-up preview |
| ⑦ | Sources in item tooltips | Bag, reward and chat-link gear tooltips get an `BayzUI - Best Gear` block: BiS per role, sources (drop, quest, vendor, craft) and, for crafted gear, reagents and where the recipe is learned. With **BayzUI - Tooltip** installed, these lines appear inside its block. |
| ⑧ | Status line | Current range and number of items found. Drag the bottom-right corner to change the window height. |

#### More features

- **BiS try-on** (the **Try on BiS** button in the gear window, or `/bzgear bis`): a character-window layout with the BiS of each slot, worn by your character's model in the middle (drag to turn). On the right, the stat and score changes against your current gear. Click a slot to pick the BiS, #2, #3… or your current item; the tabs at the top switch spec. Weapons use the better of a two-hand weapon or one-hand + off hand.
- **Scoring**: each spec has level-60 stat worths, scaled with the game's conversions at your level (Agility / Intellect to crit, rating to percent) and your attack / spell power. Hit, expertise and defense count fully only up to their caps, leaving out the item now worn in that slot. Weapon DPS counts differently for main hand, off hand and ranged.
- **Quest level check**: quest rewards you cannot pick up yet at your level (or chosen range) are left out.
- **Item sets** (BiS try-on): wearable sets by item level, optionally only those recommended for a spec, tried on piece by piece or all at once.
- **Learning sources**: loot, quest rewards and vendor lists teach the addon sources missing from its data; they show up in recommendations and tooltips at once (`/bzgear learned`, `/bzgear export`). Grey (junk) items are never recorded, and entries recorded for them earlier are removed. When a source is recorded during combat, the chat notice appears after the fight.
- **Item tooltips**: bag, reward and chat-link tooltips get BiS info per role and the sources. Hovering list rows also opens the equipped-gear comparison.
- **Full item search** (`/bzgear find name`): search the whole database by name, boss, required level, quality, source type and equip slot (weapons, armor, shields, relics, necks, rings, trinkets, …). Drag its bottom-right corner to resize it (the size is saved); it has its own background opacity slider.
- **Light background work**: the item list is built in small steps when it is needed (opening the window or showing tooltip sources) and pauses during combat, continuing afterwards.

### Filter (**Filter ▼** in the gear window)

| Group | Options | Default |
|---|---|---|
| Required level | Minimum and maximum level, Search, Auto (Lv-10) | Auto |
| Conditions | Upgrades only · Known sources only · Hide other-class items · Mob level limit (range+8) | On · Off · On · On |
| Armor materials | Cloth, leather, mail and plate to use in recommendations and search (kept per class) | All on |
| Quality | Poor, Common, Uncommon, Rare, Epic, Legendary | Uncommon · Rare · Epic |
| Sources | Crafted items · Quest rewards · Dungeons · Raids · World drops (low chance) | All on |
| Sources | New - source unknown: new items with no known source | Off |
| Sources | Drop rate cutoff: drops below this chance (0–20%) count as world drops | 1% |
| Purchase requirements | Currency purchase · Reputation required | On · On |
| Sorting · display | Recommended or the sum of chosen stats, items per slot (2–10) | Recommended |

Gear of raids that have not opened yet is left out of recommendations and search.

### Settings window (`/bzgear config`)

| Option | Description | Default |
|---|---|---|
| Language | Click the box and pick a language from the list. | Auto |
| Show sources in item tooltips | Boss, dungeon and BiS info in default tooltips | On |
| Auto-compare equipped gear | Show the equipped comparison without Shift when hovering list items. With **BayzUI - Tooltip** installed it follows that addon's “Compare with equipped gear without Shift” setting. | On |
| Show on-screen icon | Launcher icon | On |
| Record sources automatically | Record new sources from loot and vendors | On |
| Window buttons | Gear window (/bzgear), item search (/bzgear find) | - |
| Background opacity | Main window background 30–100% (5% steps) | 92% |
| Reset Window Pos / Restore icon · Support | Reset the main, item search and settings window positions, the search window size and the launcher icon | - |

### Slash commands (`/bzgear`, `/bgf`, `/bestgear`, `/내템`)

| Command | Description |
|---|---|
| `/bzgear` | Open/close the gear window |
| `/bzgear config` | Settings |
| `/bzgear find name` | Full item search window |
| `/bzgear 20-35` | Set the required-level range |
| `/bzgear craft` · `quest` · `worlddrop` | Toggle crafted items / quest rewards / low-chance world drops |
| `/bzgear new` | Toggle new items with unknown source |
| `/bzgear quality green blue epic` | Set visible qualities (`gray white green blue epic legendary`) |
| `/bzgear chance 1` | World-drop threshold (%) |
| `/bzgear icon` | Show/hide the launcher icon |
| `/bzgear rescan` | Clear the new-item cache and scan again |
| `/bzgear learned` · `/bzgear export` | Count of learned sources · export window |
| `/bzgear slot` · `/bzgear diag` · `/bzgear why itemID` · `/bzgear tip` | Per-slot summary · diagnostics · why an item is excluded · item tooltip diagnostics |
| `/bzgear reset` | Reset window positions (main, search, settings), the search window size and the icon position |
| `/bzgear lang <auto\|ko\|en\|de\|fr\|es\|ru\|cn\|tw>` | Change display language |
| `/bzgear help` | List the main commands |

### Saved data

- `BayzUI_BestGearDB`: settings, per-character level range, collapsed slots, window positions, search window size, learned sources.

### Tips

- Scores are **estimates** from per-class/role stat weights. Use your own judgement for the final call.
- Item data can take a moment to load from the game. If the status line says it is loading, wait a little.
- Right-click map search needs `BayzUI - Map Finder` to be installed.

### Working with other BayzUI addons

- **BayzUI - Tooltip**: when this addon shows its source block on a gear tooltip, BayzUI - Tooltip leaves out its own source lines for that item (this block wins). Comparing with equipped gear without Shift belongs to BayzUI - Tooltip; the matching option here turns grey.
- **BayzUI - Map Finder**: right-click to find a source on the map.

### Gamepad
- With the gamepad UI on, BayzUI windows work with a gamepad: D-pad to move, A (✕) to press, X (□) for right-click, LB/RB to scroll, B (○) to close. A key guide in your pad's button style shows under the window.
- With no game window open, press **View (Back) / Create** to move to the BayzUI frames on screen (Utility Bar, quest list and more). Press it again or B to go back.
- To use another button, set Key Bindings > AddOns > BayzUI > "Gamepad: move to / leave the BayzUI frames" (with BayzUI-MapFinder installed).

### Record sharing
- Record sharing, used by all BayzUI addons, is **on by default**. Quest NPCs, rare monster sightings, item drops and gathering spots you have seen yourself are shared with other BayzUI users.
- `/bzshare`: `on` / `off` to turn it on or off, `channel on` / `channel off` for the server channel, `status` for the current state and record counts.
- Records are not sent again and again: players exchange only what the other side does not have yet. The Players tab of the `/bzshare` window shows each player's sharing version and BayzUI addon versions.
- Drops, shops and quest rewards received during play are added to the gear sources without `/reload` (when the window or a tooltip is shown, at most once a minute, after combat).

---

## Data credits / 데이터 출처

- Item drop sources and drop chances come from **Classic-DB** of the CMaNGOS project ([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3). See `LICENSE-DATA.md` and `LICENSE-DATA-NOTICE.md`.
- 아이템 드롭처와 드롭 확률은 CMaNGOS 프로젝트의 **Classic-DB**([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3)에서 가져왔습니다. `LICENSE-DATA.md`, `LICENSE-DATA-NOTICE.md`를 참고하세요.

---

## Support / 후원

If you find this addon useful, you can support its development.

애드온이 도움이 되셨다면 개발 후원으로 응원해 주세요.

[Buy Me a Coffee ☕](https://buymeacoffee.com/qqhrqqhr2)

<a href="https://buymeacoffee.com/qqhrqqhr2"><img src="docs/images/bmc_qr.png" alt="Buy Me a Coffee 후원 QR 코드" width="220" /></a>

---

## License / 라이선스

- **Code:** GNU General Public License v3.0 (`LICENSE.txt`). Bundled Classic-DB data is also licensed under **GNU GPL v3.0** (`LICENSE-DATA.md`, `LICENSE-DATA-NOTICE.md`).
- **코드:** GNU General Public License v3.0 (`LICENSE.txt`). 포함된 Classic-DB 데이터 역시 **GNU GPL v3.0**(`LICENSE-DATA.md`, `LICENSE-DATA-NOTICE.md`)을 따릅니다.
- **Notice:** World of Warcraft content and materials are trademarks and copyrights of Blizzard Entertainment. This addon is not affiliated with Blizzard Entertainment.
- **고지:** World of Warcraft의 콘텐츠와 자료는 Blizzard Entertainment의 상표 및 저작물이며, 이 애드온은 Blizzard Entertainment와 무관합니다.

---

## Part of the BayzUI Suite (19 Modular Addons)

All **BayzUI** addons share a unified look, combat-safe architecture, gamepad navigation, and optional cross-addon integrations:

| Addon | Focus | Slash |
|---|---|---|
| [BayzUI - Bags](https://www.curseforge.com/wow/addons/bayzui-bags) | Categorized bags & empty bag groups, alt bank viewer, AH price history, gold ledger & quick junk bar for WoW Forever. | `/bzbags, /bzb` |
| [BayzUI - Best Gear](https://www.curseforge.com/wow/addons/bayzui-best-gear) **(this addon)** | Find BiS & instant gear upgrades for DPS/Tank/Heal with drop sources, crafting, quests, wishlist & 3-color bag arrows. | `/bzgear, /bzbis, /내템` |
| [BayzUI - Buff & Dispel](https://www.curseforge.com/wow/addons/bayzui-buff-dispel) | Compact party & raid grid for one-click class buffs and instant poison/disease/curse/magic dispels, combat-safe. | `/bzbd, /버프해제` |
| [BayzUI - Data](https://www.curseforge.com/wow/addons/bayzui-data) | Shared offline database for the BayzUI suite: items, Forever drops, raids, dungeons, quests, recipes & NPC spots. | `/bzdata` |
| [BayzUI - Druid Forms](https://www.curseforge.com/wow/addons/bayzui-druid-forms) | Smart one-button druid shapeshift automatically choosing aquatic, travel, cat, bear or indoor form with zero taint. | `/bzdf, /드루이드` |
| [BayzUI - Dungeon Guide](https://www.curseforge.com/wow/addons/bayzui-dungeon-guide) | WoW Forever 2D/3D dungeon & raid routes with live in-dungeon position tracking, shortest-path nav, loot & LFG search. | `/bzdg, /bzdrg, /던전` |
| [BayzUI - Error Catcher](https://www.curseforge.com/wow/addons/bayzui-error-catcher) | Lightweight Lua error, taint & blocked-action catcher with clean stack traces and one-click copy for WoW Forever. | `/bzerr, /오류` |
| [BayzUI - Fishing](https://www.curseforge.com/wow/addons/bayzui-fishing) | One-key fishing with automatic lure & rod swap, catch journal, session stats and guild-shared fish pool map markers. | `/bzfish, /낚시` |
| [BayzUI - Flight Map](https://www.curseforge.com/wow/addons/bayzui-flight-map) | Clean dedicated flight master map displaying taxi points, travel times and flight costs without world map icon clutter. | `/bzfl, /bzflight` |
| [BayzUI - Font Changer](https://www.curseforge.com/wow/addons/bayzui-font-changer) | Customize fonts and scaling independently for game UI, chat frames, floating combat numbers and nameplates (CJK ready). | `/bzfont, /글꼴` |
| [BayzUI - Frame Mover](https://www.curseforge.com/wow/addons/bayzui-frame-mover) | Drag, Ctrl+Wheel resize and permanently save positions for default WoW UI frames with combat-safe layout restoration. | `/bzmv, /bzmove, /창이동` |
| [BayzUI - Group Finder](https://www.curseforge.com/wow/addons/bayzui-group-finder) | Auto-sorted LFG dungeon chat board, easy recruitment poster, watch/ignore player notes & 100% silent addon layer swap. | `/bzgf, /파티찾기` |
| [BayzUI - Map Finder](https://www.curseforge.com/wow/addons/bayzui-map-finder) | Offline world map database for NPCs, mobs, quests, hunter pets, herb/ore heatmaps, road routing & 3D waypoint arrow. | `/bzmf, /bzmap` |
| [BayzUI - Professions](https://www.curseforge.com/wow/addons/bayzui-professions) | Browse learned & unlearned profession recipes in one tabbed window, track alt crafters and inspect reagent usage tooltips. | `/bzpr, /전문기술, /제조법` |
| [BayzUI - Quest](https://www.curseforge.com/wow/addons/bayzui-quest) | All-in-one Forever quest tracker, map pins, auto accept/turn-in, Tier 0.5/1 & Undermine tracker, PvP Hub & XP summary. | `/bzq, /bzquest` |
| [BayzUI - Tooltip](https://www.curseforge.com/wow/addons/bayzui-tooltip) | Modern unified tooltips with live auction prices, 7-day trends, gear score, unit inspect, guild info & alt bag counts. | `/bzt, /bztip, /툴팁` |
| [BayzUI - Translator](https://www.curseforge.com/wow/addons/bayzui-chat-translator) | Real-time 9-language chat translator (EN/KO/ZH/JA/RU/DE/FR/ES) with WoW terms, gamer slang dictionary & spam filter. | `/bztr, /번역` |
| [BayzUI - Unit Frames](https://www.curseforge.com/wow/addons/bayzui-unit-frames) | Sleek player, target, focus, pet, party & raid unit frames with threat glow, castbars, heal prediction & raid readiness. | `/bzuf, /유닛프레임` |
| [BayzUI - Utility Bar](https://www.curseforge.com/wow/addons/bayzui-utility-bar) | Auto-grouped utility action bar for potions, food, hearthstone, class buffs, professions & cooldowns with clean styling. | `/bzub, /bzbar` |
