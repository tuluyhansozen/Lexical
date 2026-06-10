# Lexical UI/UX Kayit ve Dokumantasyon

- Capture tarihi: 2026-02-28
- Cihaz: iPhone 16e Simulator (390x844)
- Kaynak klasor: `build/uiux_doc_artifacts/20260228-191233`
- Not: `Profile_Settings_v1` icin koordinatlar screenshot + layout tokenlarindan yaklasiklandirildi (idb companion baglanti kopmasi).

## Motion Log (Global)

| Akis | Animasyon Tipi | Duration | Easing | Tetikleyici |
|---|---|---:|---|---|
| Onboarding adim degisimi | Pager interpolation | 200ms | easeInOut | Primary CTA ile `selectedStep` degisimi |
| Onboarding progress | ScaleX fill | 400ms | easeInOut | Adim indeksi degisimi |
| Onboarding button press | Press-scale (1.0 -> 0.97) | 120ms | easeInOut | Touch-down gesture |
| Onboarding FSRS demo | State reveal + feedback | 250ms + 250ms (300ms delay) | easeInOut + easeOut | `Good` buton tap |
| Reading primer mini-sheet | Move(bottom)+opacity | spring response 0.32 | damping 0.84 | Highlighted word tap |
| Bottom tab secimi | Icon/state interpolation | 160ms | easeInOut | Tab icon tap |
| Reader acilis | fullScreenCover (system) | iOS default | system | Continue Reading tap |
| Explore word-info | Sheet detent transition (system) | iOS default | system | Matrix node tap |
| Review card degisimi | Spring-driven state swap + custom liquidGlassSwap transition | spring response 0.5 | damping 0.7 | Grade submit / session start / card lemma change |
| Stats period secimi | Explicit animation yok | 0ms (intentional) | none | Week/Month/Year button tap |
| Settings appearance | Toggle interpolation | 200ms | easeInOut | Appearance toggle tap |
| Settings daily goal | Fill + knob motion | 140-180ms + spring 0.24 | easeInOut + spring | Slider drag / accessibility increment-decrement |

## [Onboarding Landing]

Gorsel: [Onboarding_Landing_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Onboarding_Landing_v1.png)

Bilesenler: Header bar, progress bar, welcome hero text, feature pills, primary CTA

Hiyerarsi Koordinatlari:
- Header: x=130.33, y=66.5, w=129.33, h=17.0
- Body: x=63.0, y=275.0, w=264.0, h=69.0
- Footer: x=20.0, y=748.0, w=350.0, h=48.0
- Floating Button: N/A

Aktif Animasyonlar:
- Button press: scale to 0.97, 120ms, easeInOut. Trigger: touch-down on primary CTA (OnboardingComponents.swift:124-126).
- Pager change: slide-like page interpolation, 200ms, easeInOut. Trigger: selectedStep update from primary CTA (OnboardingFlowView.swift:115).
- Progress bar fill: scaleX update, 400ms, easeInOut. Trigger: step index change (OnboardingComponents.swift:69-70).

Gelistirici Notu:
- Onboarding akisinda CTA/step gecisleri tutarli; 200ms step animasyonu + 120ms press-scale mobil hissiyat icin iyi denge veriyor. A/B testte progress bar duration 320-360ms araligina cekilirse daha hizli algi saglanabilir.

## [Onboarding Calibration]

Gorsel: [Onboarding_Calibration_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Onboarding_Calibration_v1.png)

Bilesenler: Header bar, progress bar, baseline question card, 3 answer chips, primary CTA

Hiyerarsi Koordinatlari:
- Header: x=128.0, y=66.5, w=129.33, h=17.0
- Body: x=43.0, y=147.0, w=263.33, h=31.33
- Footer: x=20.0, y=748.0, w=350.0, h=48.0
- Floating Button: N/A

Aktif Animasyonlar:
- Calibration progress visuals: 200ms, easeInOut. Trigger: calibrationAnswers/calibrationQuestionIndex mutation (OnboardingStepViews.swift:287-288).
- Primary CTA press scale: 120ms, easeInOut (OnboardingComponents.swift:124-126).

Gelistirici Notu:
- Onboarding akisinda CTA/step gecisleri tutarli; 200ms step animasyonu + 120ms press-scale mobil hissiyat icin iyi denge veriyor. A/B testte progress bar duration 320-360ms araligina cekilirse daha hizli algi saglanabilir.

## [Onboarding Premium Offer]

Gorsel: [Onboarding_PremiumOffer_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Onboarding_PremiumOffer_v1.png)

Bilesenler: Premium headline, plan benefit bullets, restore/purchase area, continue free CTA

Hiyerarsi Koordinatlari:
- Header: x=142.0, y=66.5, w=129.33, h=17.0
- Body: x=29.33, y=147.0, w=173.67, h=64.33
- Footer: x=20.0, y=748.0, w=350.0, h=48.0
- Floating Button: N/A

Aktif Animasyonlar:
- Pager transition from previous/next steps: 200ms, easeInOut (OnboardingFlowView.swift:115).
- Continue-with-free CTA press: 120ms press scale, easeInOut (OnboardingComponents.swift:124-126).

Gelistirici Notu:
- Onboarding akisinda CTA/step gecisleri tutarli; 200ms step animasyonu + 120ms press-scale mobil hissiyat icin iyi denge veriyor. A/B testte progress bar duration 320-360ms araligina cekilirse daha hizli algi saglanabilir.

## [Onboarding Completion]

Gorsel: [Onboarding_Completion_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Onboarding_Completion_v1.png)

Bilesenler: Completion hero, summary chips, final start CTA

Hiyerarsi Koordinatlari:
- Header: x=130.33, y=66.5, w=129.33, h=17.0
- Body: x=65.0, y=275.0, w=260.0, h=33.67
- Footer: x=20.0, y=748.0, w=350.0, h=48.0
- Floating Button: N/A

Aktif Animasyonlar:
- Pager transition into completion step: 200ms, easeInOut (OnboardingFlowView.swift:115).
- Start-learning CTA press: 120ms press scale, easeInOut (OnboardingComponents.swift:124-126).

Gelistirici Notu:
- Onboarding akisinda CTA/step gecisleri tutarli; 200ms step animasyonu + 120ms press-scale mobil hissiyat icin iyi denge veriyor. A/B testte progress bar duration 320-360ms araligina cekilirse daha hizli algi saglanabilir.

## [Dashboard Reading Free]

Gorsel: [Dashboard_Reading_Free_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Dashboard_Reading_Free_v1.png)

Bilesenler: Reading header, article card, upgrade pill, quota label, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=16.0, y=83.0, w=119.33, h=38.33
- Body: x=32.0, y=384.67, w=136.0, h=17.0
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: N/A

Aktif Animasyonlar:
- Bottom tab selection: icon/state interpolation, 160ms, easeInOut. Trigger: tab button tap (CustomTabBar.swift:21,65).
- Reader open route uses fullScreenCover with iOS default modal motion. Trigger: Continue Reading tap (ArticleCardView.swift:58-60,82).

Gelistirici Notu:
- Reading ekraninda custom tab bar boyutu Apple standartina yakin (49pt icerik + 44pt hit target). Free/Premium durumlari ayrik CTA modeliyle net. Reader route system fullScreenCover oldugu icin gesture davranisi platformla uyumlu.

## [Dashboard Reading Premium]

Gorsel: [Dashboard_Reading_Premium_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Dashboard_Reading_Premium_v1.png)

Bilesenler: Reading header, article card, unlimited quota label, floating generate FAB, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=16.0, y=83.0, w=119.33, h=38.33
- Body: x=32.0, y=384.67, w=136.0, h=17.0
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: x=286.0, y=657.0, w=80.0, h=80.0

Aktif Animasyonlar:
- Bottom tab selection: 160ms, easeInOut (CustomTabBar.swift:21,65).
- FAB is static in resting state; no explicit idle animation token in HomeFeedView for this capture.

Gelistirici Notu:
- Reading ekraninda custom tab bar boyutu Apple standartina yakin (49pt icerik + 44pt hit target). Free/Premium durumlari ayrik CTA modeliyle net. Reader route system fullScreenCover oldugu icin gesture davranisi platformla uyumlu.

## [Explore Main]

Gorsel: [Explore_Main_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Explore_Main_v1.png)

Bilesenler: Explore header/subtitle, matrix node graph, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=23.82, y=63.87, w=110.33, h=38.0
- Body: x=157.72, y=348.22, w=86.9, h=86.9
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: N/A

Aktif Animasyonlar:
- Word info presentation uses sheet detents with iOS default sheet transition. Trigger: node tap -> infoData set (ExploreView.swift:64-77).
- Bottom tab selection: 160ms, easeInOut (CustomTabBar.swift:21,65).

Gelistirici Notu:
- Explore matrixin sheet acilisi system-detent kullaniyor; bu, iOS beklenen davranisini koruyor. Node dokunma hedefi mevcut snapshotta yeterli, ancak cok kucuk cihazlarda min 44pt hedef korunmali.

## [Explore Word Info Sheet]

Gorsel: [Explore_WordInfoSheet_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Explore_WordInfoSheet_v1.png)

Bilesenler: Word info sheet header, lexical detail blocks, add-to-deck CTA (sheet detents)

Hiyerarsi Koordinatlari:
- Header: x=160.32, y=275.32, w=69.37, h=17.26
- Body: x=59.94, y=747.29, w=270.43, h=45.07
- Footer: N/A
- Floating Button: N/A

Aktif Animasyonlar:
- Sheet enter/exit: system spring-like iOS sheet animation (default). Trigger: infoData non-nil / dismiss gesture (ExploreView.swift:64-77).

Gelistirici Notu:
- Explore matrixin sheet acilisi system-detent kullaniyor; bu, iOS beklenen davranisini koruyor. Node dokunma hedefi mevcut snapshotta yeterli, ancak cok kucuk cihazlarda min 44pt hedef korunmali.

## [Reader Open]

Gorsel: [Reader_Open_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Reader_Open_v1.png)

Bilesenler: Reader nav close button, article title, rich text body with tappable lemmas

Hiyerarsi Koordinatlari:
- Header: x=20.0, y=117.0, w=233.0, h=81.67
- Body: x=0.0, y=274.67, w=390.0, h=400.0
- Footer: N/A
- Floating Button: N/A

Aktif Animasyonlar:
- Reader enter: iOS fullScreenCover default transition (vertical modal). Trigger: showReader true (ArticleCardView.swift:58-60,82).
- Reader close: toolbar close button dismisses fullScreenCover (ArticleCardView.swift:92-94).

Gelistirici Notu:
- Reader ekraninda close kontrolu net; fullScreenCover tercihinin avantaji dikkat dagitici alt navigasyonu gizlemesi. Uzun metinlerde performans icin metin parcalama/lazy render izlenmeli.

## [Review Prompt Card]

Gorsel: [Review_PromptCard_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Review_PromptCard_v1.png)

Bilesenler: Prompt header, prompt content, grading/control surface (modal route)

Hiyerarsi Koordinatlari:
- Header: x=23.82, y=116.88, w=136.67, h=28.67
- Body: x=23.82, y=149.51, w=174.0, h=19.0
- Footer: N/A
- Floating Button: N/A

Aktif Animasyonlar:
- Prompt open: fullScreenCover default transition. Trigger: promptRoute assignment (ContentView.swift:48-53).
- Prompt close: close button sets promptRoute nil, default dismiss transition (ContentView.swift:56-58).

Gelistirici Notu:
- Review akisinda spring + liquidGlassSwap kombinasyonu farkli bir karakter veriyor. Grade submit sonrasi gecis akici; azaltilmak istenirse spring response 0.42 civarina cekilebilir.

## [Review Main]

Gorsel: [Review_Main_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Review_Main_v1.png)

Bilesenler: Recall header, progress track, recall card area, completion CTAs, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=23.82, y=62.88, w=155.67, h=28.67
- Body: x=23.67, y=512.0, w=342.67, h=53.33
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: N/A

Aktif Animasyonlar:
- Card swap/reveal flow: spring(response:0.5,damping:0.7). Trigger: active card changes, grade submit, session start (ReviewSessionView.swift:109,388,395).
- Card transition style: liquidGlassSwap (scale+blur+opacity composite) applied on card identity change (ReviewSessionView.swift:160,430-449).
- Fallback practice CTA transition: 220ms, easeInOut. Trigger: Practice Now tap (ReviewSessionView.swift:314; RecallFigmaSpec.swift:90).

Gelistirici Notu:
- Review akisinda spring + liquidGlassSwap kombinasyonu farkli bir karakter veriyor. Grade submit sonrasi gecis akici; azaltilmak istenirse spring response 0.42 civarina cekilebilir.

## [Statistics Week]

Gorsel: [Statistics_Week_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Statistics_Week_v1.png)

Bilesenler: Stats title, week/month/year segmented control, metric cards, charts/heatmap, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=98.33, y=63.0, w=193.33, h=26.33
- Body: x=24.33, y=117.33, w=113.67, h=40.0
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: N/A

Aktif Animasyonlar:
- Period switch intentionally non-animated (instant state switch). Trigger: segmented button tap (StatsView.swift:116-117).
- Premium upsell sheet uses iOS default sheet animation when locked period selected (StatsView.swift:87).

Gelistirici Notu:
- Stats period seciminde animasyonun kaldirilmasi bilincli; veri odakli UI icin anlik gecis okunurlugu artiriyor. Segment seciminde secili durum kontrasti yeterli.

## [Profile Settings]

Gorsel: [Profile_Settings_v1.png](../../build/uiux_doc_artifacts/20260228-191233/Profile_Settings_v1.png)

Bilesenler: Profile header, appearance card, daily goal liquid slider, personalization/notification cards, custom bottom tab bar

Hiyerarsi Koordinatlari:
- Header: x=16.0, y=57.0, w=74.0, h=39.0
- Body: x=16.0, y=210.0, w=358.0, h=478.0
- Footer: x=0.0, y=761.0, w=390.0, h=49.0
- Floating Button: N/A
- Koordinat Notu: Approximate from screenshot and SettingsView layout tokens; no AX dump due idb companion disconnect.

Aktif Animasyonlar:
- Appearance toggle: 200ms, easeInOut. Trigger: dark mode button tap (SettingsView.swift:169).
- Daily goal bar fill: 180ms easeInOut + spring(response:0.24,damping:0.88) for thumb/value moves (SettingsView.swift:220,519,589).
- Appearance switch knob interpolation: spring(response:0.26,damping:0.86) (SettingsView.swift:676).

Gelistirici Notu:
- Settings ekraninda toggle/slider animasyonlari modern ve kontrollu. Daily goal sliderdaki birden fazla animasyon katmani (ease + spring) hissi guclendiriyor; dusuk cihazlarda jank olursa tek spring politikasina indirilebilir.

## Kaynak Kod Referanslari

- Tab bar animasyonu: `Lexical/Features/Common/CustomTabBar.swift:21,65`
- Onboarding pager: `Lexical/Features/Onboarding/OnboardingFlowView.swift:115`
- Onboarding progress + press-scale: `Lexical/Features/Onboarding/OnboardingComponents.swift:70,124-126`
- Onboarding FSRS ve reading-primer hareketleri: `Lexical/Features/Onboarding/OnboardingStepViews.swift:103-107,575-609`
- Reader route: `Lexical/Features/Home/ArticleCardView.swift:58-60,82-100`
- Prompt route: `Lexical/ContentView.swift:48-63`
- Explore word-info sheet: `Lexical/Features/Explore/ExploreView.swift:64-77`
- Review motion modeli: `Lexical/Features/Review/ReviewSessionView.swift:109,160,314,388,395` ve `Lexical/Features/Review/RecallFigmaSpec.swift:90`
- Stats period non-animated switch: `Lexical/Features/Dashboard/StatsView.swift:116-117`
- Settings motion tokenlari: `Lexical/Features/Settings/SettingsView.swift:169,220,496,519,535,539,589,676`
