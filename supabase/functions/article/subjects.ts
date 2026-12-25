/**
 * What articles can be about, by interest. The names of the interests are the
 * same as in the app, in `Interest.swift`.
 */
const subjects = {
  travel: [
    "a long journey by train",
    "getting lost and finding something better",
    "a holiday close to home",
    "how maps changed the way we travel",
    "packing for a trip with only one small bag",
    "a night in a mountain hut",
    "why some places feel familiar at once",
    "travelling alone for the first time",
  ],
  food: [
    "how bread is made",
    "a family recipe",
    "learning to cook one dish well",
    "a market early in the morning",
    "why food tastes different outdoors",
    "a dinner where everything went wrong",
    "how spices travelled around the world",
    "a small restaurant with only one table",
  ],
  nature: [
    "why the sea is salty",
    "crossing a mountain on foot",
    "how a forest grows back",
    "why leaves change their colour",
    "a walk in heavy rain",
    "how rivers shape the land",
    "the quiet after the first snow",
    "life in a small pond",
  ],
  animals: [
    "why cats sleep so much",
    "how birds find their way",
    "why bees matter",
    "a dog that knew the way home",
    "how elephants stay in touch with each other",
    "animals that live in the city",
    "how an octopus hides",
    "a friendship between two very different animals",
  ],
  science: [
    "how glass is made",
    "why some colours feel warm",
    "an experiment that gave a surprising result",
    "how weather forecasts work",
    "why ice floats",
    "how echoes work",
    "measuring something very small",
    "how magnets help us every day",
  ],
  space: [
    "why the moon changes its shape",
    "a night of watching the stars",
    "how people live on a space station",
    "why the sky is dark at night",
    "what makes a planet different from a star",
    "building a small telescope at home",
    "how long it takes sunlight to reach us",
    "a day on Mars",
  ],
  technology: [
    "a day without a phone",
    "repairing instead of buying",
    "how a search engine finds a page",
    "a robot in the kitchen",
    "how electric cars store energy",
    "the first computer in a small village",
    "why old machines still have fans",
    "how satellites help us find our way",
  ],
  history: [
    "why people keep old things",
    "how people told the time before clocks",
    "a letter that arrived a hundred years late",
    "how paper spread around the world",
    "what an old kitchen tells us about daily life",
    "how people crossed the sea by the stars",
    "a city found under a field",
    "how the first libraries kept their books",
  ],
  art: [
    "a museum at night",
    "a photo that nobody can explain",
    "how painters made their own colours",
    "drawing the same tree every day",
    "why a simple chair can be good design",
    "a painting found behind another painting",
    "how a sculptor starts with a block of stone",
    "a wall in the city that became a picture",
  ],
  music: [
    "learning an instrument as an adult",
    "why a song stays in your head",
    "how a violin is made",
    "the first concert of a small band",
    "a choir where nobody could sing at first",
    "how an orchestra stays together",
    "the sounds of a city as music",
    "an old record from the attic",
  ],
  film: [
    "a school play",
    "how sounds are made for a film",
    "a day as an extra on a film set",
    "how a drawing learns to move",
    "the last cinema in a small town",
    "what happens behind the stage",
    "an actor who forgot every line",
    "how light changes the mood of a scene",
  ],
  books: [
    "how libraries keep old books safe",
    "a book that travelled from reader to reader",
    "a bookshop that never seems to close",
    "why people read the same book again",
    "writing the first page of a story",
    "a reading group with very different opinions",
    "a note found inside an old book",
    "how a book is printed",
  ],
  sport: [
    "running for the first time",
    "a team that always lost and kept playing",
    "how climbers plan their way up",
    "learning to swim as an adult",
    "what happens in the last minute of a match",
    "why the home team often plays better",
    "a long bicycle ride with a friend",
    "how a coach builds trust",
  ],
  games: [
    "a chess game that took a year",
    "how a video game is made",
    "why losing can be fun",
    "a board game evening with the neighbours",
    "how puzzles train patience",
    "a game that children invented",
    "how game designers hide secrets",
    "a player who always tried the strangest plan",
  ],
  work: [
    "a first day in a new job",
    "working together on a difficult project",
    "a small shop that stayed open",
    "a small mistake at work that turned out well",
    "why some meetings are too long",
    "starting a business with a friend",
    "leaving an office job to learn a craft",
    "how a good idea survives its first critics",
  ],
  friends: [
    "a neighbour who always helps",
    "a conversation on a bus",
    "sharing a flat with strangers",
    "friends who meet again after many years",
    "how a family solves a small argument",
    "a grandmother who learns to send messages",
    "why some friendships last",
    "a letter that arrived late",
  ],
  home: [
    "a garden on a roof",
    "a lost object that came back",
    "moving to a smaller home",
    "growing tomatoes on a balcony",
    "how to make a small room feel bigger",
    "an old table with a new life",
    "why we care so much about our kitchens",
    "a plant that refused to give up",
  ],
  psychology: [
    "why we forget names",
    "how habits begin",
    "why time seems to go faster as we get older",
    "the good side of being bored",
    "how we decide between two good things",
    "why a smell can bring back a memory",
    "how people learn to be patient",
    "why we see faces in clouds",
  ],
  cities: [
    "how a bridge is built",
    "why cities plant trees",
    "moving to a smaller town",
    "how an underground railway began",
    "a square where everyone meets",
    "how tall buildings stand in the wind",
    "an old factory with a new use",
    "the first bus of the morning",
  ],
  fashion: [
    "a coat that three generations wore",
    "how denim became popular everywhere",
    "learning to sew one simple thing",
    "why colours come back into fashion",
    "how wool becomes a sweater",
    "a shop that sells only second-hand clothes",
    "choosing clothes for an important day",
    "how a shoemaker works",
  ],
};

export type Interest = keyof typeof subjects;
export const interestNames = Object.keys(subjects) as [Interest, ...Interest[]];

/**
 * Picks an interest and a subject for the next article. Both are the ones that
 * the learner has not read about for the longest time, so that articles differ.
 * Someone who has chosen no interests gets a bit of everything.
 */
export function nextSubject(
  interests: Interest[],
  /** The subjects of the learner's articles, newest first. */
  earlier: string[],
): { interest: Interest; subject: string } {
  const interest = longestAgo(
    interests.length > 0 ? interests : interestNames,
    (interest) => earlier.findIndex((subject) => subjects[interest].includes(subject)),
  );
  return { interest, subject: longestAgo(subjects[interest], (subject) => earlier.indexOf(subject)) };
}

/** Prefers items that were never used, which have the place -1. Picks at random between equals. */
function longestAgo<Item>(items: Item[], place: (item: Item) => number): Item {
  const ages = items.map((item) => place(item) === -1 ? Infinity : place(item));
  const oldest = items.filter((_, index) => ages[index] === Math.max(...ages));
  return oldest[Math.floor(Math.random() * oldest.length)]!;
}
