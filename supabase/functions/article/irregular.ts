// The app's own list, which has a base word and its irregular forms on each line.
import groups from "../../../Sources/LexicalCore/Resources/irregular.json" with { type: "json" };

/** For example "went" to "go". A few forms belong to two words, such as "lay". */
export const irregularForms = new Map<string, string[]>();
for (const [base, ...forms] of groups as [string, ...string[]][]) {
  for (const form of forms) irregularForms.set(form, [...(irregularForms.get(form) ?? []), base]);
}
