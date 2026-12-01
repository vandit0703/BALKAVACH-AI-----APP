# Google Play ASO Draft — BALKAVACH

- **Date:** 2026-11-30 · **Status:** Draft for owner review. Nothing published; the website is untouched.
- **Scope:** Play Store listing only (title, short and full description, graphics, keywords). Website SEO is a separate workstream and is not covered here.
- **Evidence rule:** every feature below is verified in `docs/product/phase-5-navigation-inventory.md`. Character counts are Unicode code points measured with Python `len()`. Play counts characters similarly, but re-check in Play Console before saving.

## 1. Claims we must not make

| Don't say | Why |
|---|---|
| "Safe", "100 % safe", "complete protection", "guardian" as a promise | Not provable; blocker B-05 (ads in the YouTube embed) is open |
| "Ad-free" or "no ads" | Videos play in YouTube's own player, which **may show ads**; the app itself says so (`videoFeedAdsNotice`) |
| "AI tutor", "AI chatbot", "smart AI" | Panda uses a backend **intent engine**, not an LLM. The `pubspec` description "Bal Kavach AI" should not drive listing copy |
| "Improves grades", "guaranteed learning" | No outcome evidence |
| Screen-time control of other apps, location tracking, message/app monitoring | Not in the app |
| Interests, stories, garden watering/decorations | Unmounted or unimplemented |
| Exact video minutes per mission | Server values differ from the in-app FAQ (inventory A4.1). Say "earned video time" |
| "Free daily videos" | Avoid until the allowance policy is final |

## 2. Recommended listing

### 2.1 App title (max 30)

| Lang | Text | Chars |
|---|---|---|
| en | BALKAVACH: Missions for Kids | 28 |
| hi | BALKAVACH: बच्चों के मिशन | 25 |
| gu | BALKAVACH: બાળકો માટે મિશન | 26 |

Alternatives (en): "BALKAVACH – Family Missions" (27) · "BALKAVACH: Kids Tasks & Stars" (29).

### 2.2 Short description (max 80)

| Lang | Text | Chars |
|---|---|---|
| en | Parents set missions and approve proof; kids earn stars, rewards and video time | 79 |
| hi | माता-पिता मिशन दें और मंज़ूरी दें; बच्चे स्टार, इनाम और वीडियो समय कमाएँ | 72 |
| gu | માતા-પિતા મિશન આપે અને મંજૂરી આપે; બાળકો સ્ટાર, ઇનામ અને વીડિયો સમય કમાય | 72 |

### 2.3 Full description (max 4,000)

#### English (FULL_EN)

<!-- FULL_EN_START -->
BALKAVACH helps families turn everyday tasks and learning into missions. Parents create missions, children complete them and send a photo or a note, and parents approve. Approved missions earn stars, XP and video time.

FOR PARENTS
• Create missions: choose an idea or write your own, pick a child or everyone, set a due date, stars, XP and a video-time reward. You can also ask your child to watch a chosen video first.
• Review submissions: see the photo or note, then approve, ask to try again, or decline.
• Rewards: create rewards your child can request with stars. Approve, decline or mark them as given, and keep a history.
• Weekly reports for each child, which you can share or copy.
• Video history for each child.
• Notifications for submissions and reward requests, with category choices and quiet hours.
• Child sign-in: set a username and password for your child, or create a one-time link code for their own device. You can also start child mode on your own phone. Leaving child mode needs your email and password.
• Panda permissions: decide whether each child can chat with Panda and whether voice recognition is allowed.
• Account deletion from Settings.

FOR CHILDREN
• Daily mission choices plus missions from parents.
• Send a photo or a note when a mission is done.
• Stars, XP, levels, badges, streaks and a garden that grows as missions are approved.
• Ask for rewards with earned stars.
• Learning hub with videos, quizzes and Shorts. Video time is earned through approved missions and shown on the home screen.
• Panda, a friendly companion who answers with prepared replies, jokes and facts. Children can type or hold the microphone to talk once a parent allows it.

LANGUAGES
English, हिन्दी and ગુજરાતી.

ABOUT VIDEOS
Videos are chosen from a reviewed catalogue. YouTube videos play in YouTube's own player, which may show ads.

PRIVACY
Children's accounts are created and managed by a parent. Read our Privacy Policy for details on the data we process and how to delete it.
<!-- FULL_EN_END -->

#### Hindi (FULL_HI) — draft, needs native review

<!-- FULL_HI_START -->
BALKAVACH परिवारों को रोज़ के काम और पढ़ाई को मिशन में बदलने में मदद करता है। माता-पिता मिशन बनाते हैं, बच्चे उन्हें पूरा करके फ़ोटो या नोट भेजते हैं, और माता-पिता मंज़ूरी देते हैं। मंज़ूर मिशन पर स्टार, XP और वीडियो समय मिलता है।

माता-पिता के लिए
• मिशन बनाएँ: कोई आइडिया चुनें या अपना लिखें, एक बच्चा या सभी चुनें, तारीख, स्टार, XP और वीडियो-समय इनाम तय करें। आप पहले कोई चुना हुआ वीडियो देखने को भी कह सकते हैं।
• सबमिशन देखें: फ़ोटो या नोट देखकर मंज़ूर करें, दोबारा कोशिश करने को कहें या अस्वीकार करें।
• इनाम: ऐसे इनाम बनाएँ जिन्हें बच्चा स्टार से माँग सके। अनुरोध मंज़ूर या अस्वीकार करें, दिया गया चिह्नित करें और इतिहास देखें।
• हर बच्चे की साप्ताहिक रिपोर्ट, जिसे आप शेयर या कॉपी कर सकते हैं।
• हर बच्चे का वीडियो इतिहास।
• सबमिशन और इनाम अनुरोधों की सूचनाएँ, श्रेणी विकल्प और शांत समय के साथ।
• बच्चे का साइन-इन: यूज़रनेम और पासवर्ड सेट करें, या बच्चे के डिवाइस के लिए एक बार का लिंक कोड बनाएँ। आप अपने फ़ोन पर चाइल्ड मोड भी शुरू कर सकते हैं। चाइल्ड मोड से बाहर आने के लिए आपका ईमेल और पासवर्ड चाहिए।
• पांडा अनुमतियाँ: तय करें कि हर बच्चा पांडा से चैट कर सकता है या नहीं और आवाज़ पहचान की अनुमति है या नहीं।
• सेटिंग्स से खाता हटाने का विकल्प।

बच्चों के लिए
• रोज़ के मिशन विकल्प और माता-पिता के मिशन।
• मिशन पूरा होने पर फ़ोटो या नोट भेजें।
• स्टार, XP, लेवल, बैज, स्ट्रीक और एक बगीचा जो मंज़ूर मिशनों के साथ बढ़ता है।
• कमाए गए स्टार से इनाम माँगें।
• वीडियो, क्विज़ और शॉर्ट्स वाला लर्निंग हब। वीडियो समय मंज़ूर मिशनों से मिलता है और होम स्क्रीन पर दिखता है।
• पांडा, एक दोस्ताना साथी जो तैयार जवाब, चुटकुले और रोचक बातें बताता है। माता-पिता की अनुमति के बाद बच्चे टाइप करके या माइक दबाकर बात कर सकते हैं।

भाषाएँ
English, हिन्दी और ગુજરાતી।

वीडियो के बारे में
वीडियो एक जाँची गई सूची से चुने जाते हैं। YouTube वीडियो YouTube के अपने प्लेयर में चलते हैं, जिसमें विज्ञापन दिख सकते हैं।

गोपनीयता
बच्चों के खाते माता-पिता बनाते और संभालते हैं। हम कौन-सा डेटा प्रोसेस करते हैं और उसे कैसे हटाएँ, यह जानने के लिए हमारी गोपनीयता नीति पढ़ें।
<!-- FULL_HI_END -->

#### Gujarati (FULL_GU) — draft, needs native review

<!-- FULL_GU_START -->
BALKAVACH પરિવારોને રોજિંદા કામ અને અભ્યાસને મિશનમાં ફેરવવામાં મદદ કરે છે. માતા-પિતા મિશન બનાવે છે, બાળકો તે પૂર્ણ કરીને ફોટો અથવા નોંધ મોકલે છે, અને માતા-પિતા મંજૂરી આપે છે. મંજૂર થયેલા મિશન પર સ્ટાર, XP અને વીડિયો સમય મળે છે.

માતા-પિતા માટે
• મિશન બનાવો: કોઈ આઇડિયા પસંદ કરો અથવા પોતાનું લખો, એક બાળક અથવા બધાને પસંદ કરો, તારીખ, સ્ટાર, XP અને વીડિયો-સમય ઇનામ નક્કી કરો. તમે પહેલાં કોઈ પસંદ કરેલો વીડિયો જોવાનું પણ કહી શકો છો.
• સબમિશન જુઓ: ફોટો અથવા નોંધ જોઈને મંજૂર કરો, ફરી પ્રયાસ કરવા કહો અથવા નામંજૂર કરો.
• ઇનામ: એવા ઇનામ બનાવો જે બાળક સ્ટારથી માંગી શકે. વિનંતી મંજૂર અથવા નામંજૂર કરો, આપ્યું તરીકે ચિહ્નિત કરો અને ઇતિહાસ જુઓ.
• દરેક બાળકનો સાપ્તાહિક રિપોર્ટ, જે તમે શેર અથવા કૉપી કરી શકો છો.
• દરેક બાળકનો વીડિયો ઇતિહાસ.
• સબમિશન અને ઇનામ વિનંતીઓની સૂચનાઓ, શ્રેણી પસંદગી અને શાંત સમય સાથે.
• બાળકનું સાઇન-ઇન: યુઝરનેમ અને પાસવર્ડ સેટ કરો, અથવા બાળકના ડિવાઇસ માટે એક વખતનો લિંક કોડ બનાવો. તમે તમારા ફોન પર ચાઇલ્ડ મોડ પણ શરૂ કરી શકો છો. ચાઇલ્ડ મોડમાંથી બહાર આવવા તમારો ઈમેલ અને પાસવર્ડ જરૂરી છે.
• પાંડા પરવાનગીઓ: નક્કી કરો કે દરેક બાળક પાંડા સાથે ચેટ કરી શકે કે નહીં અને અવાજ ઓળખની પરવાનગી છે કે નહીં.
• સેટિંગ્સમાંથી એકાઉન્ટ ડિલીટ કરવાનો વિકલ્પ.

બાળકો માટે
• રોજના મિશન વિકલ્પો અને માતા-પિતાના મિશન.
• મિશન પૂર્ણ થાય ત્યારે ફોટો અથવા નોંધ મોકલો.
• સ્ટાર, XP, લેવલ, બેજ, સ્ટ્રીક અને એક બગીચો જે મંજૂર મિશન સાથે વધે છે.
• કમાયેલા સ્ટારથી ઇનામ માંગો.
• વીડિયો, ક્વિઝ અને શોર્ટ્સ સાથેનું લર્નિંગ હબ. વીડિયો સમય મંજૂર મિશનથી મળે છે અને હોમ સ્ક્રીન પર દેખાય છે.
• પાંડા, એક મિત્રતાપૂર્ણ સાથી જે તૈયાર જવાબ, રમૂજ અને રસપ્રદ વાતો કહે છે. માતા-પિતાની પરવાનગી પછી બાળકો ટાઇપ કરીને અથવા માઇક દબાવીને વાત કરી શકે છે.

ભાષાઓ
English, हिन्दी અને ગુજરાતી.

વીડિયો વિશે
વીડિયો એક ચકાસાયેલી યાદીમાંથી પસંદ કરવામાં આવે છે. YouTube વીડિયો YouTube ના પોતાના પ્લેયરમાં ચાલે છે, જેમાં જાહેરાતો દેખાઈ શકે છે.

ગોપનીયતા
બાળકોના એકાઉન્ટ માતા-પિતા બનાવે છે અને સંભાળે છે. અમે કયો ડેટા પ્રોસેસ કરીએ છીએ અને તેને કેવી રીતે ડિલીટ કરવો તે જાણવા અમારી ગોપનીયતા નીતિ વાંચો.
<!-- FULL_GU_END -->

| Version | Chars (max 4,000) |
|---|---|
| FULL_EN | 2003 |
| FULL_HI | 1951 |
| FULL_GU | 1950 |

Review notes: "Videos are chosen from a reviewed catalogue" reflects backend moderation/screening (made-for-kids and screening flags). Keep it only if the owner confirms the review process in production (B-12 is open). The ads sentence is deliberate. Removing it conflicts with the in-app notice and B-05.

## 3. Screenshot sequence (phone, 1080×1920 or larger; 8 frames)

Capture from a test family with neutral demo names and no real child photos. Use the same frames in each language (captions localized).

| # | Screen (route) | Caption en | Caption hi | Caption gu |
|---|---|---|---|---|
| 1 | Parent Hub `/parent` | Create missions for your children | अपने बच्चों के लिए मिशन बनाएँ | તમારાં બાળકો માટે મિશન બનાવો |
| 2 | Child Missions `/child/missions` (today's choices) | Kids pick today's missions | बच्चे आज के मिशन चुनते हैं | બાળકો આજના મિશન પસંદ કરે છે |
| 3 | Mission submit (photo + note) | Send a photo or a note when it's done | पूरा होने पर फ़ोटो या नोट भेजें | પૂર્ણ થાય ત્યારે ફોટો અથવા નોંધ મોકલો |
| 4 | Approvals `/parent/approvals` | You review and approve | आप देखकर मंज़ूरी देते हैं | તમે જોઈને મંજૂરી આપો |
| 5 | Child Home `/child` (video-time card + Learn tiles) | Approved missions earn video time | मंज़ूर मिशन से वीडियो समय मिलता है | મંજૂર મિશનથી વીડિયો સમય મળે છે |
| 6 | Learning Hub, Quizzes tab | Videos, quizzes and Shorts | वीडियो, क्विज़ और शॉर्ट्स | વીડિયો, ક્વિઝ અને શોર્ટ્સ |
| 7 | Rewards `/child/rewards` | Stars, badges and family rewards | स्टार, बैज और परिवार के इनाम | સ્ટાર, બેજ અને પરિવારના ઇનામ |
| 8 | Panda talk sheet | Chat with Panda once a parent allows it | माता-पिता की अनुमति के बाद पांडा से बात करें | માતા-પિતાની પરવાનગી પછી પાંડા સાથે વાત કરો |

Avoid frames showing a YouTube player with ads, real faces, real emails, or the credentials dialog.

## 4. Feature graphic (1024×500)

- Message: **"Missions → Approval → Stars & video time"** (hi: "मिशन → मंज़ूरी → स्टार और वीडियो समय"; gu: "મિશન → મંજૂરી → સ્ટાર અને વીડિયો સમય").
- Visual: existing Panda art (`assets/images`) beside a mission card and star pill. No new art required. Keep text under ~20 % of the area and nothing important in the outer safe margin.
- Don't use shield/"protection" imagery that implies a safety guarantee.

## 5. Keyword groups (for natural use in copy, not stuffing)

| Group | en | hi | gu |
|---|---|---|---|
| Core | kids missions, chores for kids, kids tasks, family missions | बच्चों के मिशन, बच्चों के काम | બાળકો માટે મિશન, બાળકોનાં કામ |
| Parent control (accurate) | parent approval, reward chart, star chart | माता-पिता की मंज़ूरी, इनाम चार्ट | માતા-પિતાની મંજૂરી, ઇનામ ચાર્ટ |
| Motivation | stars, badges, streaks, rewards for kids | स्टार, बैज, इनाम | સ્ટાર, બેજ, ઇનામ |
| Learning | kids quizzes, learning videos, educational Shorts | बच्चों की क्विज़, सीखने के वीडियो | બાળકો માટે ક્વિઝ, શીખવાના વીડિયો |
| Screen time (careful) | earned video time, video time reward | वीडियो समय इनाम | વીડિયો સમય ઇનામ |
| Language | Hindi kids app, Gujarati kids app | हिंदी बच्चों का ऐप | ગુજરાતી બાળકો માટે ઍપ |

Each term appears at most once or twice in the full description. Play ignores keyword fields, so relevance comes from title, short and full description plus engagement.

## 6. Category and listing settings (owner to confirm)

- Category: **Parenting** or **Education**. Choose deliberately: Education + "Designed for Families" triggers stricter Families review.
- Target audience in Play Console: includes under-13 → Families policy applies (see `phase-5-implementation-plan.md` legal list).
- Contact email: `hello@balkavach.tech` (the address shown in-app). Privacy Policy URL required (B-01).

## 7. Competitor research questions (external research not done in this pass)

1. Which Indian-language family task/reward apps rank for "बच्चों के काम" / "chores app India", and what are their titles and short descriptions?
2. Do top competitors list under Parenting or Education, and do they participate in Designed for Families?
3. Which screenshot caption patterns (benefit-first vs feature-first) dominate the top 10?
4. How do competitors disclose YouTube or video ads?
5. Typical rating themes in reviews (sign-in friction, child device linking, notifications) that our listing should address truthfully.
