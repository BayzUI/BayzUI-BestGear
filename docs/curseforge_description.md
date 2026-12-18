<!--
CurseForge Project ID: 1728236
CurseForge title: BayzUI Best Gear - Forever BiS, Upgrades & Drop Guide
CurseForge slug: bayzui-best-gear
CurseForge categories: Boss Encounters, Loot, Character Advancement
CurseForge summary (EN): Find BiS & instant gear upgrades for DPS/Tank/Heal with drop sources, crafting, quests, wishlist & 3-color bag arrows.
CurseForge summary (KO): 직업·레벨별 BiS 및 즉시 업그레이드 장비 탐색, 던전·제작·퀘스트 출처 안내, 위시리스트, 가방 3색 업그레이드 화살표.
-->
# BayzUI - Best Gear

**English** · [한국어](#한국어)

Finds the **best gear you can wear right now** for your class and level, slot by slot, and tells you **where it comes from**: dungeon boss and drop chance, profession craft, quest reward or vendor. DPS, healing and tank specs are compared side by side, with the estimated score change versus what you are wearing.

![Gear window](https://raw.githubusercontent.com/BayzUI/BayzUI-BestGear/main/docs/images/ui_en.png)

![Settings window](https://raw.githubusercontent.com/BayzUI/BayzUI-BestGear/main/docs/images/settings_en.png)

*In-game screenshots with the addon set to English. The game client is Korean, so game text such as zone, item and spell names stays Korean. Character and player names and chat text are blurred.*

## Features

### Gear window (`/bzgear`)
- One column per spec (for example Retribution / Holy / Protection), one block per slot; click a slot header to fold it in every column.
- Sort by recommendation (score from per-spec stat worth) or by the sum of chosen stats (armor, DPS, Strength, Agility, Stamina, Intellect, Spirit).
- The score uses each spec's level-60 stat worth, scaled to your level and your attack / spell power; hit, expertise and defense count fully only up to their caps. The "BiS criteria" button shows the worth of every stat and your hit against the cap.
- **Try on BiS** (`/bzgear bis`): a character-window view with the BiS of every slot on your character's model, the stat and score changes against your current gear, and #2, #3… or your current item to pick per slot.
- Required-level range you can type, or "Auto" (your level - 10 up to your level) that follows you as you level.
- **Filter** button: armor materials, sources (dungeons, raids, crafted, quests, world drops), currency and reputation offers, quality and sorting in one place. Gear of raids that have not opened yet is left out.
- **Item sets** in the try-on view: wearable sets, with the ones recommended for a spec.
- Green rows and ▲ mark upgrades; `BiS` marks the top score in the current range (always listed, `Equipped` when you wear it) and `#2`, `#3`… the alternatives better than your gear; the third line shows the required level and source.
- Hover a row for the comparison with your equipped item and the estimated score. Right-click to find the source on the map (with BayzUI - Map Finder), Shift+click to link, Ctrl+click to preview.
- Preview other classes from the "My character" menu (the class being shown is marked). Drop-down menus close when you click anywhere else.
- Drag the bottom-right corner to change the window height; the background opacity is set in the settings.

### Item tooltips
- Bag, reward and chat-link gear shows BiS per role and the sources; crafted gear also lists reagents and where the recipe is learned.

### Item search (`/bzgear find name`)
- Search the whole database by name, boss, required level, quality, source type and slot (weapons, armor, shields, relics, necks, rings, trinkets…).
- The window can be resized from its bottom-right corner; the size is remembered.

### More
- Learns sources that are missing from its data while you loot, take quest rewards or browse vendors. Grey (junk) items are skipped, and "source recorded" messages that come in during combat are shown after the fight.
- Quest rewards you cannot pick up yet at your level are left out.
- The item list is built in the background in small steps and pauses during combat.

## Working with other BayzUI addons
- **BayzUI - Tooltip**: when this addon shows its source block on a gear tooltip, BayzUI - Tooltip leaves out its own source lines for that item. Comparing with equipped gear without Shift is set in BayzUI - Tooltip; the option here turns grey while it is installed.
- **BayzUI - Map Finder**: right-click a row to find its source on the map.

## Gamepad
- With the gamepad UI on, BayzUI windows work with a gamepad: D-pad to move, A (✕) to press, X (□) for right-click, LB/RB to scroll, B (○) to close. A key guide in your pad's button style shows under the window.
- With no game window open, press **View (Back) / Create** to move to the BayzUI frames on screen. Press it again or B to go back.
- To use another button: Key Bindings > AddOns > BayzUI > "Gamepad: move to / leave the BayzUI frames" (with BayzUI-MapFinder installed).

## Record sharing
- Shared by all BayzUI addons and **on by default**: quest NPCs, rare monster sightings, item drops and gathering spots you have seen yourself are shared with other BayzUI users.
- `/bzshare on` / `off`, `/bzshare channel on` / `off`, `/bzshare status`

## Commands
- `/bzgear` (`/bgf`, `/bestgear`, `/내템`) — open the gear window
- `/bzgear config` — settings
- `/bzgear find name` — full item search
- `/bzgear 20-35` — set the required-level range
- `/bzgear reset` — put the windows and the launcher icon back
- `/bzgear help` — list the commands

Scores are estimates from per-class and per-role stat weights.

Languages: English, 한국어, Deutsch, Français, Español, Русский, 简体中文, 繁體中文.

---

## 한국어

내 직업과 레벨에서 **지금 입을 수 있는 가장 좋은 장비**를 부위별로 찾아 주고, 그 장비가 **어디서 나오는지**(던전 보스 · 드랍률 / 전문기술 제작 / 퀘스트 보상 / 상인 판매) 알려 주는 애드온입니다. 딜 · 힐 · 탱 특성을 나란히 비교하고, 지금 입은 장비보다 얼마나 좋은지(추정 점수 변화 %)도 보여 줍니다.

![추천 장비 창](https://raw.githubusercontent.com/BayzUI/BayzUI-BestGear/main/docs/images/ui_ko.png)

![설정창](https://raw.githubusercontent.com/BayzUI/BayzUI-BestGear/main/docs/images/settings_ko.png)

*실제 게임 화면입니다(WoW Forever, 한국어 클라이언트). 캐릭터 · 다른 플레이어 이름과 채팅 내용은 가렸습니다.*

## 기능

### 추천 장비 창 (`/bzgear`)
- 특성별 열(예: 징벌 / 신성 / 보호), 부위별 묶음. 부위 제목을 누르면 모든 열에서 접고 펼칩니다.
- 추천순(특성별 능력치 가치로 매긴 점수) 또는 고른 스탯(방어도 · 초당 공격력 · 힘 · 민첩성 · 체력 · 지능 · 정신력)의 합계 순으로 정렬.
- 점수는 특성별 60레벨 기준 능력치 가치를 내 레벨과 전투력·주문력에 맞춰 계산하고, 적중 · 숙련 · 방어 숙련은 상한까지만 높게 칩니다. "BiS 기준" 단추로 능력치별 가치와 지금 적중·상한을 볼 수 있습니다.
- **BiS 착용** (`/bzgear bis`): 캐릭터 창 모양으로 부위마다 BiS를 내 캐릭터 모델에 입혀 보고, 지금 장비와 비교한 능력치·점수 변화를 봅니다. 부위마다 2위 · 3위…나 지금 장비로 바꿔 볼 수 있습니다.
- 요구 레벨 범위를 직접 입력하거나 "자동"(내 레벨-10 ~ 내 레벨)으로 두면 레벨이 오를 때 같이 바뀝니다.
- **필터** 단추: 방어구 재질, 출처(던전·공격대·제작·퀘스트·월드 드랍), 화폐·평판 구매, 등급, 정렬을 한곳에서 고릅니다. 아직 열리지 않은 공격대 장비는 나오지 않습니다.
- 착용 보기의 **세트 장비**: 착용할 수 있는 세트와 특성별 권장 세트를 입어 봅니다.
- 녹색 행과 ▲는 업그레이드, `BiS`는 지금 범위에서 점수 1위(늘 보이고, 끼고 있으면 `착용 중`), `2위` · `3위`…는 지금 장비보다 좋은 대체품, 셋째 줄은 요구 레벨과 획득처.
- 행에 마우스를 올리면 착용 장비와의 비교와 추정 점수. 우클릭: 지도에서 획득처 찾기(BayzUI - Map Finder), Shift+클릭: 링크, Ctrl+클릭: 미리보기.
- "내 캐릭터" 메뉴에서 다른 직업도 미리 볼 수 있습니다(지금 보고 있는 직업이 표시됨). 펼침 메뉴는 바깥을 누르면 닫힙니다.
- 오른쪽 아래 모서리를 끌어 창 높이를 바꾸고, 배경 불투명도는 설정창에서 정합니다.

### 아이템 툴팁
- 가방 · 보상 · 채팅 링크 장비에 역할별 BiS 여부와 획득처를 표시하고, 제작품은 재료와 도안 배우는 곳까지 보여 줍니다.

### 아이템 검색 (`/bzgear find 이름`)
- 이름 · 보스 · 요구 레벨 · 품질 · 획득처 종류 · 부위(무기 · 방어구 · 방패 · 성물 · 목걸이 · 반지 · 장신구 등)로 전체 데이터베이스를 찾습니다.
- 오른쪽 아래 모서리를 끌어 창 크기를 바꿀 수 있고, 크기는 저장됩니다.

### 그 밖의 기능
- 루팅 · 퀘스트 보상 · 상인 목록에서 데이터에 없던 획득처를 배워 바로 반영합니다. 회색(잡동사니) 아이템은 기록하지 않으며, 전투 중에 기록된 알림은 전투가 끝난 뒤 채팅에 표시합니다.
- 지금 레벨에서 받을 수 없는 퀘스트 보상은 후보에서 뺍니다.
- 아이템 목록은 배경에서 조금씩 만들고, 전투 중에는 잠시 멈춥니다.

## 다른 BayzUI 애드온과 함께 쓰기
- **BayzUI - Tooltip**: 장비 툴팁에 이 애드온의 획득처 블록이 나오면 BayzUI - Tooltip은 그 아이템의 획득처 줄을 생략합니다. "Shift 없이 착용 장비 비교"는 BayzUI - Tooltip에서 설정하며, 설치되어 있는 동안 이 애드온의 해당 칸은 회색이 됩니다.
- **BayzUI - Map Finder**: 행을 우클릭하면 획득처를 지도에서 찾습니다.

## 게임패드
- 게임패드 UI를 켜면 BayzUI 창을 패드로 다룰 수 있습니다. 방향키로 이동, A(✕)로 누르기, X(□)로 오른쪽 클릭, LB/RB로 스크롤, B(○)로 닫기입니다. 창 아래에 연결된 패드 모양으로 키 안내가 나옵니다.
- 블리자드 창이 열려 있지 않을 때 **보기(Back) / Create 버튼**을 누르면 화면의 BayzUI 프레임으로 이동합니다. 다시 누르거나 B를 누르면 돌아갑니다.
- 다른 버튼을 쓰려면: 설정 > 단축키 > 애드온 > BayzUI > "게임패드: BayzUI 창으로 이동/돌아가기" (BayzUI-MapFinder 설치 시)

## 기록 공유
- 모든 BayzUI 애드온이 함께 쓰며 **기본으로 켜져 있습니다**. 직접 확인한 퀘스트 NPC, 희귀 몬스터 목격, 아이템 드롭, 채집 위치를 다른 BayzUI 사용자와 나눕니다.
- `/bzshare on` / `off` (또는 `/공유`), `/bzshare channel on` / `off`, `/bzshare status`

## 명령어
- `/bzgear` (`/bgf`, `/bestgear`, `/내템`) — 추천 장비 창
- `/bzgear config` (`설정`) — 설정창
- `/bzgear find 이름` (`검색 이름`) — 전체 아이템 검색
- `/bzgear 20-35` — 요구 레벨 범위 지정
- `/bzgear 초기화` (`reset`) — 창과 런처 아이콘 위치 초기화
- `/bzgear 도움말` (`help`) — 명령어 목록

점수는 직업 · 역할별 스탯 가중치로 계산한 추정치입니다.

지원 언어: English, 한국어, Deutsch, Français, Español, Русский, 简体中文, 繁體中文.

---

**Support:** If you find this addon useful, you can support its development. [Buy Me a Coffee ☕](https://buymeacoffee.com/qqhrqqhr2)

**후원:** 애드온이 도움이 되셨다면 개발 후원으로 응원해 주세요. [Buy Me a Coffee ☕](https://buymeacoffee.com/qqhrqqhr2)

---

**Data credits:** Item drop sources and drop chances come from **Classic-DB** of the CMaNGOS project ([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3). Its license ships with the addon (`LICENSE-DATA.md`).

**데이터 출처:** 아이템 드롭처와 드롭 확률은 CMaNGOS 프로젝트의 **Classic-DB**([cmangos/classic-db](https://github.com/cmangos/classic-db), GNU GPL v3)에서 가져왔습니다. 라이선스 파일(`LICENSE-DATA.md`)을 애드온에 함께 넣었습니다.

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

## BayzUI 통합 애드온 시리즈 (19종)

모든 **BayzUI** 애드온은 통일된 디자인·전투 안전 구조·게임패드 조작 및 상호 연동을 지원합니다:

| 애드온 | 주요 기능 | 명령어 |
|---|---|---|
| [BayzUI - Bags](https://www.curseforge.com/wow/addons/bayzui-bags) | 분류별 통합 가방·가방 종류별 빈 칸 분류, 부캐 가방·은행, 경매장 시세 그래프·장바구니, 골드 원장, 잡템 빠른 삭제. | `/bzbags, /bzb` |
| [BayzUI - Best Gear](https://www.curseforge.com/wow/addons/bayzui-best-gear) **(현재 애드온)** | 직업·레벨별 BiS 및 즉시 업그레이드 장비 탐색, 던전·제작·퀘스트 출처 안내, 위시리스트, 가방 3색 업그레이드 화살표. | `/bzgear, /bzbis, /내템` |
| [BayzUI - Buff & Dispel](https://www.curseforge.com/wow/addons/bayzui-buff-dispel) | 파티·공격대 직업 버프와 독·질병·저주·마법 디버프 해제를 클릭 한 번으로 시전하는 전투 안전 보조 그리드. | `/bzbd, /버프해제` |
| [BayzUI - Data](https://www.curseforge.com/wow/addons/bayzui-data) | BayzUI 애드온들이 함께 쓰는 오프라인 게임 자료 (아이템, Forever 드롭, 던전·레이드, 제조법, 퀘스트, NPC 위치). | `/bzdata` |
| [BayzUI - Druid Forms](https://www.curseforge.com/wow/addons/bayzui-druid-forms) | 단축키 하나로 물속·야외·실내·전투 상황에 맞는 드루이드 변신을 자동 선택하는 전투 안전 원버튼 변신 애드온. | `/bzdf, /드루이드` |
| [BayzUI - Dungeon Guide](https://www.curseforge.com/wow/addons/bayzui-dungeon-guide) | WoW Forever 2D/3D 던전·레이드 공략 경로, 던전 내 실시간 위치 추정·최단 경로 내비게이션, 드롭 필터, LFG 바로가기. | `/bzdg, /bzdrg, /던전` |
| [BayzUI - Error Catcher](https://www.curseforge.com/wow/addons/bayzui-error-catcher) | Lua 오류·애드온 차단·경고를 깔끔한 창에 모아 원클릭으로 복사할 수 있는 경량 오류 수집기. | `/bzerr, /오류` |
| [BayzUI - Fishing](https://www.curseforge.com/wow/addons/bayzui-fishing) | 원버튼 낚시, 자동 미끼·낚싯대 착용, 세션 통계, 어종 도감, 세계지도 낚시 포인트·물고기 떼 공유. | `/bzfish, /낚시` |
| [BayzUI - Flight Map](https://www.curseforge.com/wow/addons/bayzui-flight-map) | 비행 조련사 대화 시 다른 애드온 아이콘 없이 목적지·요금·예상 비행 시간만 깔끔하게 보여주는 전용 비행 지도. | `/bzfl, /bzflight` |
| [BayzUI - Font Changer](https://www.curseforge.com/wow/addons/bayzui-font-changer) | 게임 UI·채팅창·전투 숫자·이름표의 글꼴과 크기를 각각 자유롭게 바꾸는 다국어(한글/CJK 완벽 대응) 글꼴 변경기. | `/bzfont, /글꼴` |
| [BayzUI - Frame Mover](https://www.curseforge.com/wow/addons/bayzui-frame-mover) | 기본 게임 UI 창을 드래그로 자유롭게 이동·저장하고 Ctrl+마우스 휠로 크기를 조절하는 전투 안전 창 이동기. | `/bzmv, /bzmove, /창이동` |
| [BayzUI - Group Finder](https://www.curseforge.com/wow/addons/bayzui-group-finder) | 채팅 파티 모집 글 던전별 자동 정리, 모집 글 작성기, 관심·차단 플레이어 메모, 채팅 도배 없는 100% 무음 위상 이동. | `/bzgf, /파티찾기` |
| [BayzUI - Map Finder](https://www.curseforge.com/wow/addons/bayzui-map-finder) | 오프라인 월드맵 몬스터·NPC·퀘스트·사냥꾼 야수 검색, 서식지 히트맵, 도로 경로 안내, 시체 웨이포인트 화살표. | `/bzmf, /bzmap` |
| [BayzUI - Professions](https://www.curseforge.com/wow/addons/bayzui-professions) | 전문 기술 창 옆에 배우지 않은 전문 기술 탭을 추가해 전체 제조법·획득처·재료 용도·부캐 보유 기술을 한눈에 확인. | `/bzpr, /전문기술, /제조법` |
| [BayzUI - Quest](https://www.curseforge.com/wow/addons/bayzui-quest) | 퀘스트 추적기·지도 핀·자동 수락/완료(호위 보호), Forever Tier 0.5/1·언더마인 일일·PvP 허브·레벨업 성장 요약. | `/bzq, /bzquest` |
| [BayzUI - Tooltip](https://www.curseforge.com/wow/addons/bayzui-tooltip) | 캐릭터·NPC·아이템·주문·퀘스트 통합 스타일 툴팁, 경매장 시세·7일 추세, 장비 점수·살펴보기, 부캐 보유 수량. | `/bzt, /bztip, /툴팁` |
| [BayzUI - Translator](https://www.curseforge.com/wow/addons/bayzui-chat-translator) | 9개 언어(한·영·중·일·러·독·불·스) 실시간 채팅 번역, 와우 용어·게임 은어 사전 내장, 스팸 필터 지원. | `/bztr, /번역` |
| [BayzUI - Unit Frames](https://www.curseforge.com/wow/addons/bayzui-unit-frames) | 내 캐릭터·대상·대상의 대상·주시·소환수·파티·공격대 통합 유닛프레임, 시전바, 위협 강조, 공격대 준비 점검 창. | `/bzuf, /유닛프레임` |
| [BayzUI - Utility Bar](https://www.curseforge.com/wow/addons/bayzui-utility-bar) | 물약·음식·귀환석·전문기술·직업 보조 스킬을 자동 분류해 보여주는 깔끔한 전투 안전 유틸리티 단축바. | `/bzub, /bzbar` |
