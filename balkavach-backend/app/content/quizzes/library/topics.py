"""Language-neutral plan for the quiz library expansion (157 new topics).

Each topic is written once per language (en, hi, gu) in the batch modules; everything that must be identical across
the three versions -- subject, difficulty, age range, pass mark, rewards, retry -- is defined only here, so the
translations cannot drift apart. Slugs follow the original pack: ``{language}-{key}-{difficulty}``.

Rewards follow the original pack's conventions:
  easy, ages up to 7  -> 60 % pass, 5 stars, 10 XP
  easy, older         -> 60 % pass, 8 stars, 15 XP
  medium              -> 60 % pass, 10 stars, 20 XP
  hard                -> 70 % pass, 15 stars, 25 XP
"""

from __future__ import annotations

from dataclasses import dataclass

LANGUAGES = ("en", "hi", "gu")


@dataclass(frozen=True)
class Topic:
	key: str
	subject: str
	difficulty: str
	age_min: int
	age_max: int

	def slug(self, language: str) -> str:
		return f"{language}-{self.key}-{self.difficulty}"

	@property
	def pass_percent(self) -> int:
		return 70 if self.difficulty == "hard" else 60

	@property
	def star_reward(self) -> int:
		if self.difficulty == "hard":
			return 15
		if self.difficulty == "medium":
			return 10
		return 5 if self.age_max <= 7 else 8

	@property
	def xp_reward(self) -> int:
		if self.difficulty == "hard":
			return 25
		if self.difficulty == "medium":
			return 20
		return 10 if self.age_max <= 7 else 15


def _t(key: str, subject: str, difficulty: str, age_min: int, age_max: int) -> Topic:
	return Topic(key, subject, difficulty, age_min, age_max)


E, MD, H = "easy", "medium", "hard"

TOPICS: tuple[Topic, ...] = (
	# -- easy (63) ---------------------------------------------------------------------------------
	_t("colours-around-us", "general", E, 4, 7),
	_t("shapes-around-us", "math", E, 4, 7),
	_t("farm-animals", "animals", E, 4, 7),
	_t("animal-babies", "animals", E, 4, 7),
	_t("counting-fun", "math", E, 4, 7),
	_t("my-body-senses", "health", E, 4, 7),
	_t("clean-hands-healthy-me", "health", E, 4, 7),
	_t("vehicles-transport", "general", E, 4, 7),
	_t("community-helpers", "general", E, 4, 7),
	_t("pets-and-care", "animals", E, 4, 7),
	_t("family-and-home", "general", E, 4, 7),
	_t("good-manners", "general", E, 4, 7),
	_t("clothes-for-weather", "general", E, 4, 7),
	_t("english-alphabet-sounds", "english", E, 4, 7),
	_t("how-animals-move", "animals", E, 4, 7),
	_t("weather-and-seasons", "nature", E, 5, 8),
	_t("day-and-night", "science", E, 5, 8),
	_t("musical-instruments", "general", E, 5, 8),
	_t("birds-around-us", "animals", E, 5, 8),
	_t("insects-and-bugs", "animals", E, 5, 8),
	_t("sea-creatures", "animals", E, 5, 8),
	_t("jungle-animals", "animals", E, 4, 8),
	_t("rhyming-words", "english", E, 5, 8),
	_t("opposite-words", "english", E, 4, 8),
	_t("hindi-varnamala", "hindi", E, 5, 8),
	_t("gujarati-kakko", "gujarati", E, 5, 8),
	_t("adding-up", "math", E, 5, 8),
	_t("taking-away", "math", E, 5, 8),
	_t("patterns-and-sequences", "logic", E, 5, 8),
	_t("odd-one-out", "logic", E, 5, 8),
	_t("positions-and-directions", "logic", E, 5, 8),
	_t("road-safety", "safety", E, 5, 8),
	_t("festivals-of-india", "culture", E, 5, 8),
	_t("feelings-and-friendship", "general", E, 4, 8),
	_t("safe-at-home", "safety", E, 5, 8),
	_t("trees-and-plants", "nature", E, 5, 8),
	_t("saving-water", "nature", E, 5, 8),
	_t("food-groups", "health", E, 5, 8),
	_t("teeth-and-smile", "health", E, 4, 8),
	_t("floating-and-sinking", "science", E, 5, 8),
	_t("sun-moon-stars", "science", E, 5, 8),
	_t("sounds-around-us", "science", E, 5, 8),
	_t("telling-time", "math", E, 6, 9),
	_t("indian-money", "math", E, 6, 9),
	_t("days-and-months", "math", E, 6, 9),
	_t("national-symbols-of-india", "general", E, 6, 9),
	_t("fire-safety", "safety", E, 6, 9),
	_t("sleep-and-exercise", "health", E, 6, 9),
	_t("sports-and-games", "general", E, 6, 9),
	_t("computer-parts", "technology", E, 6, 9),
	_t("screens-and-devices", "technology", E, 6, 9),
	_t("magnet-magic", "science", E, 6, 9),
	_t("ice-water-steam", "science", E, 6, 9),
	_t("light-and-shadows", "science", E, 6, 9),
	_t("where-food-comes-from", "nature", E, 6, 9),
	_t("english-action-words", "english", E, 6, 9),
	_t("english-naming-words", "english", E, 6, 9),
	_t("hindi-first-words", "hindi", E, 6, 9),
	_t("gujarati-first-words", "gujarati", E, 6, 9),
	_t("my-country-india", "geography", E, 6, 9),
	_t("land-and-water-forms", "geography", E, 6, 9),
	_t("dinosaurs-long-ago", "history", E, 6, 9),
	_t("reduce-reuse-recycle", "nature", E, 6, 9),
	# -- medium (63) -------------------------------------------------------------------------------
	_t("times-tables", "math", MD, 7, 10),
	_t("place-value", "math", MD, 7, 10),
	_t("english-plurals-articles", "english", MD, 7, 10),
	_t("fractions-first-steps", "math", MD, 8, 11),
	_t("measuring-units", "math", MD, 8, 11),
	_t("story-sums", "math", MD, 8, 11),
	_t("sharing-and-dividing", "math", MD, 8, 11),
	_t("shopping-math", "math", MD, 8, 11),
	_t("maps-and-directions", "geography", MD, 8, 11),
	_t("food-chains", "science", MD, 8, 11),
	_t("solid-liquid-gas", "science", MD, 8, 11),
	_t("water-cycle", "science", MD, 8, 11),
	_t("rocks-and-soil", "science", MD, 8, 11),
	_t("animal-groups", "animals", MD, 8, 11),
	_t("amazing-birds", "animals", MD, 8, 11),
	_t("seeds-and-flowers", "nature", MD, 8, 11),
	_t("vitamins-and-minerals", "health", MD, 8, 11),
	_t("safe-online-basics", "safety", MD, 8, 11),
	_t("computer-software-basics", "technology", MD, 8, 11),
	_t("english-tenses", "english", MD, 8, 11),
	_t("english-synonyms-antonyms", "english", MD, 8, 11),
	_t("english-punctuation", "english", MD, 8, 11),
	_t("hindi-sangya-sarvanam", "hindi", MD, 8, 11),
	_t("hindi-vilom-paryayvachi", "hindi", MD, 8, 11),
	_t("gujarati-vyakaran", "gujarati", MD, 8, 11),
	_t("gujarati-virudharthi", "gujarati", MD, 8, 11),
	_t("number-puzzles", "logic", MD, 8, 11),
	_t("rivers-of-india", "geography", MD, 8, 12),
	_t("continents-and-oceans", "geography", MD, 8, 12),
	_t("famous-monuments", "history", MD, 8, 12),
	_t("angles-and-shapes", "math", MD, 9, 12),
	_t("mountains-and-deserts", "geography", MD, 9, 12),
	_t("simple-machines", "science", MD, 9, 12),
	_t("light-and-reflection", "science", MD, 9, 12),
	_t("science-of-sound", "science", MD, 9, 12),
	_t("electric-circuits", "science", MD, 9, 12),
	_t("forces-and-motion", "science", MD, 9, 12),
	_t("animal-adaptations", "animals", MD, 9, 12),
	_t("endangered-animals", "animals", MD, 9, 12),
	_t("forests-and-wildlife", "nature", MD, 9, 12),
	_t("pollution-and-us", "nature", MD, 9, 12),
	_t("first-aid", "health", MD, 9, 12),
	_t("germs-and-diseases", "health", MD, 9, 12),
	_t("disaster-preparedness", "safety", MD, 9, 12),
	_t("how-the-internet-works", "technology", MD, 9, 12),
	_t("coding-thinking", "technology", MD, 9, 12),
	_t("analogies", "logic", MD, 9, 12),
	_t("series-completion", "logic", MD, 9, 12),
	_t("world-capitals", "geography", MD, 9, 13),
	_t("states-of-india", "geography", MD, 9, 13),
	_t("freedom-fighters", "history", MD, 9, 13),
	_t("ancient-india", "history", MD, 9, 13),
	_t("indian-scientists", "history", MD, 9, 13),
	_t("great-inventions", "history", MD, 9, 13),
	_t("mind-matters", "health", MD, 9, 13),
	_t("hindi-muhavare", "hindi", MD, 9, 13),
	_t("gujarati-kahevato", "gujarati", MD, 9, 13),
	_t("sports-and-olympics", "general", MD, 9, 13),
	_t("art-and-dance-of-india", "culture", MD, 9, 13),
	_t("space-missions-isro", "science", MD, 9, 13),
	_t("clean-energy", "nature", MD, 10, 13),
	_t("coding-and-decoding", "logic", MD, 10, 13),
	_t("government-and-citizens", "general", MD, 10, 14),
	# -- hard (31) ---------------------------------------------------------------------------------
	_t("mental-math-challenge", "math", H, 10, 14),
	_t("percentages-and-ratios", "math", H, 11, 15),
	_t("factors-hcf-lcm", "math", H, 11, 14),
	_t("area-perimeter-volume", "math", H, 11, 14),
	_t("data-and-averages", "math", H, 11, 14),
	_t("algebra-basics", "math", H, 12, 15),
	_t("cells-and-microbes", "science", H, 11, 15),
	_t("human-organ-systems", "science", H, 11, 15),
	_t("elements-and-compounds", "science", H, 12, 15),
	_t("electricity-and-magnetism", "science", H, 12, 15),
	_t("astronomy-deep-space", "science", H, 12, 15),
	_t("ecosystems-and-ecology", "nature", H, 11, 15),
	_t("climate-change", "nature", H, 11, 15),
	_t("water-resources", "nature", H, 11, 15),
	_t("world-geography-extremes", "geography", H, 11, 15),
	_t("india-geography-advanced", "geography", H, 11, 15),
	_t("earth-structure", "geography", H, 12, 15),
	_t("medieval-india", "history", H, 12, 15),
	_t("world-history-milestones", "history", H, 12, 15),
	_t("scientists-and-discoveries", "history", H, 11, 15),
	_t("indian-constitution", "general", H, 12, 15),
	_t("money-and-banking", "general", H, 12, 15),
	_t("logical-deduction", "logic", H, 11, 15),
	_t("critical-thinking-puzzles", "logic", H, 11, 15),
	_t("artificial-intelligence", "technology", H, 11, 15),
	_t("cyber-security", "technology", H, 12, 15),
	_t("how-computers-think", "technology", H, 12, 15),
	_t("english-figures-of-speech", "english", H, 11, 15),
	_t("english-advanced-vocabulary", "english", H, 11, 15),
	_t("hindi-sahitya", "hindi", H, 11, 15),
	_t("gujarati-sahitya", "gujarati", H, 11, 15),
)

TOPICS_BY_KEY: dict[str, Topic] = {topic.key: topic for topic in TOPICS}
