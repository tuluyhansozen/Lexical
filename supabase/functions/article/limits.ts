/** Every number that decides how many articles learners get. Change them only here. */

/**
 * How long after an article the next one can be written. Both are a bit shorter than a
 * week and a day, so that a learner who reads at about the same time never has to wait.
 */
export const hoursBetweenArticles = { free: 6.5 * 24, premium: 16 };

export const wordsPerArticle = { fewest: 5, most: 8 };

/** Failed tries cost money too. */
export const mostFailuresPerDay = 5;

/** Keeps the bill small if someone misuses the server. Raise it as the number of learners grows. */
export const mostArticlesPerDayForEveryone = 200;

/** The server stops a function after 150 seconds. */
export const secondsToWrite = 120;
