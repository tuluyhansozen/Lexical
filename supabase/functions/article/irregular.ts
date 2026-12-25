/** Irregular forms and the word that a dictionary lists them under. */
const groups = `
be am is are was were been being
have has had having
do does did done
go goes went gone
become became
begin began begun
bend bent
bind bound
bite bit bitten
blow blew blown
break broke broken
bring brought
build built
buy bought
catch caught
choose chose chosen
come came
cling clung
creep crept
deal dealt
dig dug
draw drew drawn
drink drank drunk
drive drove driven
eat ate eaten
fall fell fallen
feed fed
feel felt
fight fought
find found
flee fled
fling flung
fly flew flown
forbid forbade forbidden
forget forgot forgotten
forgive forgave forgiven
freeze froze frozen
get got gotten
give gave given
grind ground
grow grew grown
hang hung
hear heard
hide hid hidden
hold held
keep kept
kneel knelt
know knew known
lay laid
lead led
leave left
lend lent
lie lay lain lying
light lit
lose lost
make made
mean meant
meet met
overcome overcame
pay paid
ride rode ridden
ring rang rung
rise rose risen
run ran
say said
see saw seen
seek sought
sell sold
send sent
shake shook shaken
shine shone
shoot shot
show shown
shrink shrank shrunk
sing sang sung
sink sank sunk
sit sat
sleep slept
slide slid
speak spoke spoken
spend spent
spin spun
stand stood
steal stole stolen
stick stuck
sting stung
strike struck
strive strove striven
swear swore sworn
sweep swept
swim swam swum
swing swung
take took taken
teach taught
tear tore torn
tell told
think thought
throw threw thrown
understand understood
undertake undertook undertaken
wake woke woken
wear wore worn
weave wove woven
weep wept
win won
withdraw withdrew withdrawn
withstand withstood
write wrote written
man men
woman women
child children
person people
foot feet
tooth teeth
goose geese
mouse mice
analysis analyses
basis bases
crisis crises
hypothesis hypotheses
phenomenon phenomena
criterion criteria
good better best
bad worse worst
far further furthest farther farthest
little less least
many more most
i me my mine myself
you your yours yourself yourselves
he him his himself
she her hers herself
it its itself
we us our ours ourselves
they them their theirs themselves
who whom whose
this these
that those
a an
will would
can could
shall should
may might
`;

/** For example "went" to "go". A few forms belong to two words, such as "lay". */
export const irregularForms = new Map<string, string[]>();
for (const line of groups.trim().split("\n")) {
  const [base, ...forms] = line.split(" ") as [string, ...string[]];
  for (const form of forms) irregularForms.set(form, [...(irregularForms.get(form) ?? []), base]);
}
