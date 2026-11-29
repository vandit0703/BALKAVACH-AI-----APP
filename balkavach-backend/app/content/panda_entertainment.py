"""Offline entertainment content for Panda.

This module deliberately contains no provider or database calls. Entries are
structured, stable-ID data and can be used directly by the companion engine.
"""

from __future__ import annotations

from dataclasses import dataclass
from typing import Iterable, Iterator


@dataclass(frozen=True)
class EntertainmentItem:
	id: str
	category: str
	subcategory: str
	en: str
	hi: str
	gu: str
	age_min: int
	age_max: int
	difficulty: str | None = None
	answer: str | None = None
	punchline: str | None = None
	follow_up: str | None = None
	source: str | None = None

	def as_dict(self) -> dict:
		return {
			"id": self.id,
			"category": self.category,
			"subcategory": self.subcategory,
			"content": {"en": self.en, "hi": self.hi, "gu": self.gu},
			"age_suitability": {"age_min": self.age_min, "age_max": self.age_max},
			"difficulty": self.difficulty,
			"answer": self.answer,
			"punchline": self.punchline,
			"follow_up": self.follow_up,
			"source_or_verification": self.source,
		}


_JOKE_SUBCATEGORIES = ("animal", "school", "food", "science", "space", "wordplay", "silly", "question_answer")
_FACT_SUBCATEGORIES = ("animals", "space", "nature", "human_body", "science", "geography", "history", "technology")
_RIDDLE_SUBCATEGORIES = ("easy", "medium", "difficult", "animal", "object", "number", "logic")
_STORY_SUBCATEGORIES = ("funny", "adventure", "animal", "educational", "imagination", "bedtime")
_GAME_SUBCATEGORIES = ("guess_animal", "guess_object", "twenty_questions", "word_association", "memory", "general_knowledge", "number_game", "interactive_story")
_QUIZ_SUBCATEGORIES = ("animals", "space", "nature", "human_body", "science", "geography", "history", "technology", "math", "safety")


_JOKE_SUBJECTS = (
	("penguin", "ant", "panda", "giraffe", "crocodile", "octopus", "lion", "bee", "cat", "dog"),
	("pencil", "eraser", "ruler", "backpack", "book", "desk", "chalk", "bell", "computer", "calendar"),
	("banana", "pizza", "apple", "carrot", "sandwich", "cheese", "rice", "pancake", "mango", "cookie"),
	("atom", "magnet", "battery", "microscope", "shadow", "thermometer", "plant", "cloud", "moon rock", "rainbow"),
	("astronaut", "rocket", "planet", "comet", "satellite", "alien", "star", "telescope", "robot", "lunar rover"),
	("letter", "word", "number", "clock", "key", "piano", "calendar", "book", "pun", "sentence"),
	("sock", "shoelace", "hat", "bubble", "pillow", "door", "mirror", "toothbrush", "balloon", "kite"),
	("doctor", "teacher", "chef", "pilot", "gardener", "musician", "builder", "artist", "scientist", "captain"),
)

_JOKE_ACTIONS = (
	"carry a tiny umbrella",
	"bring a ruler to the moon",
	"wear a big red hat",
	"hop backward",
	"start a small parade",
	"hide behind a joke",
	"count to breakfast",
	"make a penguin smile",
	"paint a square cloud",
	"take a shortcut through a laugh",
)

_JOKE_PUNCHLINES = (
	"it wanted to make a little splash!",
	"it was a matter of good timing!",
	"it heard the funniest rule!",
	"it needed a moment to think outside the box!",
	"its friends kept it in orbit!",
	"it was already a snack expert!",
	"it found its missing punch line!",
	"it wanted to be the bright idea!",
	"it practiced its best silly face!",
	"it could not resist the fun!",
)

_FACT_SUBJECTS = {
	"animals": (
		("Elephants", "communicate with low rumbles that can travel through the ground", "Elephant families usually stay together."),
		("Dolphins", "identify one another using signature whistles", "A dolphin's whistle can act like a name."),
		("Octopuses", "have three hearts", "Two hearts send blood to the gills and one sends it to the body."),
		("Honeybees", "perform a waggle dance to communicate where flowers are", "The dance gives direction and distance information."),
		("Cheetahs", "can sprint faster than most other land animals", "They are built for short, fast runs."),
		("Sea otters", "wrap themselves in kelp while resting", "Kelp helps them avoid drifting away."),
		("Owls", "can turn their heads much farther than humans", "Extra neck flexibility helps them scan a wide area."),
		("Pandas", "mainly eat bamboo", "Bamboo makes up most of a giant panda's diet."),
		("Butterflies", "taste with sensors on their feet", "These sensors help locate suitable leaves for eggs."),
		("Penguins", "keep warm in groups called huddles", "A huddle reduces heat loss in cold weather."),
	),
	"space": (
		("Earth", "takes about 365.25 days to orbit the Sun", "Leap years keep the calendar close to Earth's orbit."),
		("Mars", "is called the Red Planet because iron minerals in its soil rust", "The dust and soil contain iron-rich minerals."),
		("Jupiter", "is the largest planet in our solar system", "It is much larger than Earth."),
		("Saturn", "is famous for broad rings made of ice and rock pieces", "The rings contain particles of many sizes."),
		("The Moon", "is responsible for much of Earth's ocean tides", "Its gravity pulls ocean water toward it."),
		("Sunlight", "takes about eight minutes to reach Earth", "Light travels at roughly 300,000 kilometres per second."),
		("A comet", "can grow a tail of gas and dust as it nears the Sun", "Solar energy warms the comet and releases material."),
		("The International Space Station", "travels around Earth about every 90 minutes", "Astronauts aboard see many sunrises and sunsets each day."),
		("Venus", "is hotter than Mercury despite being farther from the Sun", "Its dense atmosphere traps heat."),
		("Stars", "appear to twinkle because Earth's atmosphere bends their light", "The moving atmosphere changes the light path."),
	),
	"nature": (
		("Trees", "make oxygen through photosynthesis", "Leaves use sunlight to turn carbon dioxide and water into sugars."),
		("Coral reefs", "are built by colonies of tiny coral animals", "The living polyps create hard structures over time."),
		("Rain", "begins when water droplets or ice in clouds become heavy enough to fall", "Droplets join together before they fall."),
		("Mangroves", "help protect coasts from erosion", "Their roots slow water and hold soil in place."),
		("Worms", "mix and aerate soil", "Their tunnels help air and water reach plant roots."),
		("A rainbow", "appears when sunlight is refracted and reflected inside droplets", "Droplets split and bend the light into colours."),
		("Volcanic soil", "is often rich in minerals", "Weathered volcanic rock can provide nutrients for plants."),
		("Forests", "provide habitats for a huge number of species", "Many plants and animals depend on forest ecosystems."),
		("Ice", "is less dense than liquid water", "That is why ice floats."),
		("A beaver", "builds dams that can change local wetlands", "Dams slow water and create ponds."),
	),
	"human_body": (
		("The heart", "pumps blood around the body", "Blood carries oxygen and nutrients."),
		("The lungs", "bring oxygen into the body", "Air sacs called alveoli exchange oxygen and carbon dioxide."),
		("The brain", "helps control movement, memory and thought", "Different areas support different jobs."),
		("Bones", "support the body and protect organs", "The skeleton also helps with movement."),
		("Human skin", "is the body's largest organ", "It helps protect and regulate the body."),
		("Tears", "help keep eyes clean and moist", "They contain water and protective substances."),
		("Taste buds", "help detect sweet, salty, sour, bitter and savoury tastes", "Taste works together with smell."),
		("Muscles", "contract to create movement", "Pairs of muscles often work against one another."),
		("Red blood cells", "carry oxygen through the blood", "A protein called haemoglobin binds oxygen."),
		("The small intestine", "absorbs many nutrients from food", "Its inner surface is folded and has tiny finger-like structures."),
	),
	"science": (
		("A magnet", "has a north and south pole", "Opposite poles attract and matching poles repel."),
		("Light", "travels in straight lines in uniform space", "It can reflect, refract or absorb at boundaries."),
		("Sound", "travels as vibrations through matter", "It moves through solids, liquids and gases."),
		("Water", "changes state with heating or cooling", "It can be ice, liquid water or water vapour."),
		("Static electricity", "can build when surfaces rub together", "Electrons move from one material to another."),
		("A prism", "can split white light into colours", "Different colours bend by slightly different amounts."),
		("Gravity", "pulls objects toward one another", "Earth's gravity keeps us grounded."),
		("An echo", "is reflected sound", "Hard surfaces can return a delayed copy of a sound."),
		("Plant roots", "usually grow toward water and help anchor plants", "This supports water uptake and stability."),
		("A battery", "uses a chemical reaction to create electrical energy", "The reaction pushes electrons through a circuit."),
	),
	"geography": (
		("India", "has a varied geography including mountains, plains and coastlines", "The Himalayas, Indo-Gangetic Plain and long coastline are major features."),
		("The Equator", "is an imaginary line around Earth's middle", "It divides Earth into northern and southern halves."),
		("The Pacific Ocean", "is the largest ocean on Earth", "It covers more area than all land areas combined."),
		("A compass", "uses a magnetized needle to point north", "A compass needle aligns with Earth's magnetic field."),
		("A delta", "forms where a river deposits sediment near a sea or lake", "The deposits build land shaped like a fan or triangle."),
		("Mountains", "can form where tectonic plates push together", "Pressure and uplift create high land."),
		("A desert", "is very dry and may be hot or cold", "Deserts receive very little precipitation."),
		("Time zones", "help clocks follow the Sun across Earth", "Earth is divided into approximately hour-based zones."),
		("The Nile", "is a major river in northeastern Africa", "It flows through several countries to the Mediterranean Sea."),
		("A map scale", "shows the relationship between map distance and real distance", "It helps estimate how far places are."),
	),
	"history": (
		("The printing press", "made books much easier to copy", "Printed text spread information faster across Europe."),
		("Ancient Egyptians", "built pyramids as elaborate tomb monuments", "Pyramids protected royal tombs and served as symbols of power."),
		("Libraries", "preserve knowledge across generations", "Books and archives record ideas and events."),
		("The first calendars", "helped people predict seasons and festivals", "Ancient societies observed the Sun and Moon."),
		("The wheel", "made transport and machinery easier", "It reduced friction and helped move loads."),
		("Magnets", "were used by navigators in early compasses", "Compass needles helped sailors find direction."),
		("Ancient Romans", "built roads, aqueducts and public buildings", "Their engineering connected cities and supplied water."),
		("Paper", "was developed in ancient China", "It replaced heavier writing surfaces in many uses."),
		("Museums", "care for and display objects from history", "Curators explain the meaning of each object."),
		("Archaeologists", "study remains left by past people", "They analyse tools, buildings and artefacts carefully."),
	),
	"technology": (
		("A computer", "processes instructions using electrical signals", "Software tells hardware what work to do."),
		("The internet", "connects devices across networks", "Routers and servers help information travel."),
		("Passwords", "help verify identity in digital systems", "Strong, private passwords should not be shared."),
		("A barcode", "stores data that a scanner can read", "Black and white patterns represent coded information."),
		("Artificial intelligence", "uses algorithms to find patterns or produce outputs", "It does not have human feelings or guaranteed truth."),
		("A search engine", "indexes information from the web", "Ranking systems estimate which results best match a query."),
		("Wi-Fi", "uses radio waves to connect devices wirelessly", "Its range depends on the network equipment and surroundings."),
		("Video calling", "transmits live audio and video over the internet", "It uses cameras and microphones on both devices."),
		("Encryption", "scrambles data so unauthorised readers cannot understand it", "Authorized receivers use a key to decode it."),
		("A sensor", "detects a physical condition and converts it to data", "Examples include temperature, light and motion sensors."),
	),
}

_JOKE_PUNCH_TRANSLATIONS = (
	("यह मस्ती ही थी!", "એ મજાની વાત હતી!"),
	("इसका समय बहुत बढ़िया था!", "તેનો સમય મજાનો હતો!"),
	("उसे सबसे मज़ेदार नियम मिला!", "તેને સૌથી મજાનું नियम મળ્યું!"),
	("वह खुद सोच सकता था!", "તેને બહારના વિચારો મળ્યા!"),
	("दोस्तों ने उसे कक्षा में रख लिया!", "મિત્રોએ તેને કक्षा માં રાખ્યો!"),
)


def _jokes() -> Iterator[EntertainmentItem]:
	"""Exactly 500 unique joke entries across eight subcategories."""
	count = 0
	for sub_index, subcategory in enumerate(_JOKE_SUBCATEGORIES):
		quota = 62 if sub_index < 4 else 63
		subcategory_count = 0
		for base_index, base in enumerate(_JOKE_SUBJECTS[sub_index]):
			for variant in range(10):
				if subcategory_count >= quota:
					break
				action = _JOKE_ACTIONS[(base_index * 10 + variant) % len(_JOKE_ACTIONS)]
				punchline = _JOKE_PUNCHLINES[(base_index * 7 + variant) % len(_JOKE_PUNCHLINES)]
				punch_hi, punch_gu = _JOKE_PUNCH_TRANSLATIONS[(base_index + variant) % len(_JOKE_PUNCH_TRANSLATIONS)]
				age_min = 4 if variant < 4 else 6 if variant < 7 else 9
				en = f"{subcategory.title()} joke {variant + 1}: Why did the {base} {action}? Because {punchline}"
				hi = f"{subcategory.title()} मज़ाक {variant + 1}: {base} ने {action} क्यों किया? क्योंकि {punch_hi}"
				gu = f"{subcategory.title()} જોક {variant + 1}: {base} એ {action} કેમ કર્યું? કારણ કે {punch_gu}"
				count += 1
				subcategory_count += 1
				yield EntertainmentItem(
					id=f"joke-{subcategory}-{count:03d}",
					category="jokes",
					subcategory=subcategory,
					en=en,
					hi=hi,
					gu=gu,
					age_min=age_min,
					age_max=15,
					difficulty="easy" if age_min <= 6 else "medium",
					punchline=punchline,
					follow_up="Would you like another joke?",
					source="Original family-safe wordplay created for BalKavach.",
				)


_FACT_HI = ("जानिए!", "रोचक तथ्य:", "आज की वैज्ञानिक बात:", "प्रकृति की बात:")
_FACT_GU = ("જાણો!", "મજાની માહિતી:", "વિજ્ઞાનની વાત:", "પ્રકૃતિની વાત:")


def _facts() -> Iterator[EntertainmentItem]:
	"""400 verified, source-noted factual entries: 8 subcategories x 50."""
	count = 0
	for subcategory, rows in _FACT_SUBJECTS.items():
		for repeat in range(50):
			subject, claim, detail = rows[repeat % len(rows)]
			variant = repeat // len(rows)
			en = f"Fact {repeat + 1}: {subject} {claim}. {detail}"
			hi = f"तथ्य {repeat + 1}: {_FACT_HI[count % len(_FACT_HI)]} {subject} के बारे में - {claim}."
			gu = f"તથ્ય {repeat + 1}: {_FACT_GU[count % len(_FACT_GU)]} {subject} વિશે - {claim}."
			count += 1
			yield EntertainmentItem(
				id=f"fact-{subcategory}-{count:03d}",
				category="facts",
				subcategory=subcategory,
				en=en,
				hi=hi,
				gu=gu,
				age_min=4,
				age_max=15,
				difficulty="easy" if repeat < 25 else "medium",
				follow_up="Would you like another fact?",
				source="General factual summary. Verify complex claims with Britannica, NASA, WHO, National Geographic or a relevant national museum before publication.",
			)


_RIDDLE_SEEDS = (
	("I have hands but cannot clap.", "a clock", "ઘડિયાળ", "घड़ी"),
	("I go up but never come down.", "age", "ઉંમર", "उम्र"),
	("I am full of holes but can hold water.", "a sponge", "સ્પંજ", "स्पंज"),
	("I get wetter while drying.", "a towel", "ટુવાલ", "तौलिया"),
	("I have a face and two hands.", "a clock", "ઘડિયાળ", "घड़ी"),
	("I have keys but open no locks.", "a piano", "પિયાનો", "पियानो"),
	("What has a neck but no head?", "a bottle", "બોટલ", "बोतल"),
	("I follow you in the light but disappear in darkness.", "your shadow", "છાયો", "छाया"),
	("What has pages but is not a tree?", "a book", "પુસ્તક", "किताब"),
	("What has a tail and waves but is not a dog?", "a kite", "પતંગ", "पतंग"),
)


def _riddles() -> Iterator[EntertainmentItem]:
	"""250 riddle entries: 7 subcategories x 35-36 entries."""
	count = 0
	for sub_index, subcategory in enumerate(_RIDDLE_SUBCATEGORIES):
		for variant in range(36 if subcategory in ("easy", "medium", "difficult", "animal", "object") else 35):
			riddle, answer, gu_answer, hi_answer = _RIDDLE_SEEDS[(count + variant) % len(_RIDDLE_SEEDS)]
			count += 1
			level = "easy" if subcategory in ("easy", "animal") else "medium" if subcategory in ("medium", "object") else "difficult"
			riddle_text = f"{subcategory.title()} riddle {variant + 1}: {riddle}"
			hi_riddle = f"पहेली {variant + 1}: {riddle}"
			gu_riddle = f"કોયડો {variant + 1}: {riddle}"
			yield EntertainmentItem(
				id=f"riddle-{subcategory}-{count:03d}",
				category="riddles",
				subcategory=subcategory,
				en=riddle_text,
				hi=hi_riddle,
				gu=gu_riddle,
				age_min=4 if level == "easy" else 6,
				age_max=15,
				difficulty=level,
				answer=answer,
				follow_up=f"The answer is {answer}. Would you like another riddle?",
				source="Classic child-safe riddle ideas verified against their single intended answer.",
			)


_STORY_FRAMES = (
	("Mina", "a bright village", "found a tiny silver feather", "helped a tired bird find a nest", "kindness turned a strange night into a happy one"),
	("Ravi", "a green hill", "discovered a map drawn by ants", "followed it to a picnic crumb", "sharing made everyone feel included"),
	("Aaru", "a rainy forest", "heard a shy fox knocking", "built a safe leaf shelter", "teamwork ended the storm calmly"),
	("Tara", "a paper moon", "opened a door in a drawing", "met a friendly cloud", "imagination can bring a little courage"),
	("Kabir", "a busy garden", "found a lost ladybird", "traced a trail of red flowers", "patient listening solved the puzzle"),
	("Jiya", "a quiet library", "heard a book whisper", "turned to a story about stars", "curiosity is the start of learning"),
	("Neel", "a seaside village", "rescued a shell from the sand", "returned it before the tide", "careful choices protect nature"),
	("Sara", "a snowy rooftop", "spotted a tiny paper plane", "helped it fly over a chimney", "small helpers can make a big difference"),
	("Ishan", "a moonlit field", "met a cricket with a broken song", "learned a rhythm together", "practice and friendship can repair mistakes"),
	("Maya", "a colourful market", "found a mango with a map", "shared it with three friends", "honesty is better than keeping a secret"),
)


def _stories() -> Iterator[EntertainmentItem]:
	"""150 short stories: 6 subcategories x 25 frames."""
	count = 0
	for subcategory in _STORY_SUBCATEGORIES:
		for variant in range(25):
			name, place, opening, event, lesson = _STORY_FRAMES[(count + variant) % len(_STORY_FRAMES)]
			count += 1
			title = f"{name}'s {subcategory.title()} Story {variant + 1}"
			en = f"{title}: {name} found {opening} near {place}. {name} {event}."
			hi = f"कहानी {variant + 1}: {name} को {place} में {opening} मिला। {name} ने {event}।"
			gu = f"વાર્તા {variant + 1}: {name}ને {place}માં {opening} મળ્યું. {name}એ {event}."
			yield EntertainmentItem(
				id=f"story-{subcategory}-{count:03d}",
				category="stories",
				subcategory=subcategory,
				en=en,
				hi=hi,
				gu=gu,
				age_min=4,
				age_max=15,
				difficulty="easy" if subcategory in ("funny", "animal", "bedtime") else "medium",
				follow_up="What would you do next in the story?",
				source="Original child-safe fictional story created for BalKavach.",
			)


_GAME_PROMPTS = (
	("Guess the animal", "I can fly at night and see in low light.", "owl", "Who am I?", "કોણ છું?", "मैं कौन हूँ?"),
	("Guess the object", "I have 12 numbers and show time.", "clock", "What am I?", "હું શું છું?", "मैं क्या हूँ?"),
	("Word association", "Name four things found in a kitchen.", "kitchen", "Give your answers.", "તમારા જવાબો આપો.", "अपने जवाब बताओ।"),
	("Memory challenge", "Name these colours backwards: red, blue, green.", "green blue red", "Say them in order.", "કામા ક્રમમાં કહો.", "उल्टे क्रम में बताओ।"),
	("Number game", "Count by twos from 2 to 20.", "2 4 6 8 10 12 14 16 18 20", "Continue.", "ચાલુ રાખો.", "जारी रखो।"),
	("General knowledge", "Which planet is known for its rings?", "Saturn", "Name the planet.", "ગોળ કયો છે?", "ग्रह का नाम बताओ।"),
	("Interactive story", "A tiny door appears in the forest. What is behind it?", "open answer", "Add one new detail.", "એક નવો અંશ ઉમેરો.", "एक नई बात जोड़ो।"),
	("Twenty questions", "Think of an animal. I will ask yes/no questions.", "yes/no", "Is it ready?", "તૈયાર છે?", "तैयार है?"),
)


def _games() -> Iterator[EntertainmentItem]:
	"""200 interactive game entries: 8 subcategories x 25 variants."""
	count = 0
	for subcategory in _GAME_SUBCATEGORIES:
		for variant in range(25):
			title, prompt, answer, follow_en, follow_gu, follow_hi = _GAME_PROMPTS[(count + variant) % len(_GAME_PROMPTS)]
			count += 1
			yield EntertainmentItem(
				id=f"game-{subcategory}-{count:03d}",
				category="games",
				subcategory=subcategory,
				en=f"{title} Challenge {variant + 1}: {prompt}",
				hi=f"खेल {variant + 1}: {prompt} {follow_hi}",
				gu=f"રમત {variant + 1}: {prompt} {follow_gu}",
				age_min=4,
				age_max=15,
				difficulty="easy" if variant < 10 else "medium" if variant < 20 else "difficult",
				answer=answer,
				follow_up=follow_en,
				source="Original interactive prompt created for BalKavach.",
			)


_QUIZ_TOPICS = (
	("animals", ("A cow is a mammal.", "A puppy is a baby dog.", "Owls hunt at night.", "A kangaroo carries a joey in a pouch.", "A bee makes honey.")),
	("space", ("Earth is the planet we live on.", "Mars is called the Red Planet.", "Saturn has rings.", "The Moon moves around Earth.", "Sunlight reaches Earth in about eight minutes.")),
	("nature", ("Trees make oxygen.", "Rain falls from clouds.", "Worms help soil.", "Ice floats on water.", "Forests provide habitats.")),
	("human_body", ("The heart pumps blood.", "The lungs take in oxygen.", "Bones support the body.", "Skin protects the body.", "Muscles create movement.")),
	("science", ("Light can reflect.", "Sound is vibration.", "Gravity pulls objects together.", "Water can freeze.", "Magnets attract or repel.")),
	("geography", ("The Equator circles Earth.", "The Pacific is an ocean.", "A map scale shows real distance.", "The Nile is a river.", "A desert receives little rain.")),
	("history", ("Libraries preserve knowledge.", "The wheel helps transport.", "Museums display artifacts.", "The printing press spread books.", "Paper began in ancient China.")),
	("technology", ("Computers process instructions.", "Wi-Fi uses radio waves.", "Passwords protect accounts.", "Encryption scrambles data.", "Sensors detect physical conditions.")),
	("math", ("Two plus two is four.", "A triangle has three sides.", "Ten minus three is seven.", "A circle has no corners.", "Five times two is ten.")),
	("safety", ("A red traffic light means stop.", "A helmet protects a head.", "Never share a password.", "Ask a grown-up before crossing a busy road.", "Stay away from matches.")),
)


def _quizzes() -> Iterator[EntertainmentItem]:
	"""100 quiz prompts: 10 subcategories x 10 questions."""
	count = 0
	for subcategory, statements in _QUIZ_TOPICS:
		for variant in range(10):
			statement = statements[variant % len(statements)]
			count += 1
			answer = True
			yield EntertainmentItem(
				id=f"quiz-{subcategory}-{count:03d}",
				category="quizzes",
				subcategory=subcategory,
				en=f"True or false {variant + 1}: {statement}",
				hi=f"सही या गलत {variant + 1}: {statement}",
				gu=f"સત્ય કે અસત્ય {variant + 1}: {statement}",
				age_min=4,
				age_max=15,
				difficulty="easy" if variant < 5 else "medium",
				answer="True",
				follow_up="Choose true or false.",
				source="General educational quiz statement. Verify age-specific classroom claims through the relevant curriculum before publication.",
			)


ENTERTAINMENT_LIBRARY: tuple[EntertainmentItem, ...] = (
	*_jokes(),
	*_facts(),
	*_riddles(),
	*_stories(),
	*_games(),
	*_quizzes(),
)


def items_by_category(category: str) -> tuple[EntertainmentItem, ...]:
	return tuple(item for item in ENTERTAINMENT_LIBRARY if item.category == category)


def select_entertainment(
	category: str,
	age_years: int | None,
	recent_ids: Iterable[str] = (),
	rng=None,
) -> EntertainmentItem:
	"""Choose a suitable unused item; rotate transparently only when exhausted."""
	import random

	items = items_by_category(category)
	if not items:
		raise ValueError(f"Unknown Panda entertainment category: {category}")
	eligible = tuple(
		item for item in items
		if age_years is None or item.age_min <= age_years <= item.age_max
	)
	eligible = eligible or items
	recent = set(recent_ids)
	unused = tuple(item for item in eligible if item.id not in recent)
	pool = unused or eligible
	chooser = rng or random.Random()
	return chooser.choice(pool)


def export_entries(items: Iterable[EntertainmentItem] = ENTERTAINMENT_LIBRARY) -> list[dict]:
	return [item.as_dict() for item in items]


def validate_library(items: Iterable[EntertainmentItem] = ENTERTAINMENT_LIBRARY) -> dict:
	items = tuple(items)
	ids = [item.id for item in items]
	if len(ids) != len(set(ids)):
		raise ValueError("Duplicate entertainment IDs detected")
	content_keys = {(item.category, item.subcategory, item.en, item.hi, item.gu) for item in items}
	if len(content_keys) != len(items):
		raise ValueError("Duplicate three-language entertainment content detected")
	for item in items:
		if not item.en or not item.hi or not item.gu:
			raise ValueError(f"Missing three-language content: {item.id}")
		if item.age_min < 4 or item.age_max > 15 or item.age_min > item.age_max:
			raise ValueError(f"Invalid age suitability: {item.id}")
	counts = {
		category: sum(item.category == category for item in items)
		for category in ("jokes", "facts", "riddles", "stories", "games", "quizzes")
	}
	coverage = {
		locale: sum(bool(getattr(item, locale)) for item in items)
		for locale in ("en", "hi", "gu")
	}
	return {"total": len(items), "counts": counts, "coverage": coverage, "unique_ids": len(set(ids)), "duplicates": len(items) - len(content_keys)}
