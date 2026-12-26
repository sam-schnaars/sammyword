// Screenplay: one scene prompt a day, the same for every script, rotating by
// Sammy Word day number. Optional: it's a nudge for the day's pages, not a
// rule. Edit the list to change the rotation without an app update (both
// apps read `prompt` from /api/scripts).
export const PROMPTS = [
  'Someone finds a note that was never meant for them.',
  'Two strangers share an umbrella that is clearly too small.',
  'The power goes out in the middle of an argument.',
  'A character lies about something tiny, and it snowballs.',
  'Someone returns to a place they swore they would never go back to.',
  'A wrong number turns into the most important call of the day.',
  'Two characters want the last slice of something.',
  'A pet does something that changes the plan.',
  'Someone has to tell the truth in under one minute.',
  'An elevator gets stuck between floors.',
  'A character receives a gift they hate and must pretend to love it.',
  'Two old friends meet and neither remembers why they stopped talking.',
  'Someone practices a speech out loud and gets overheard.',
  'A road trip takes the wrong exit.',
  'A character finds out they have been saying a word wrong their whole life.',
  'A job interview goes strangely well.',
  'The group chat sees a message that was meant for one person.',
  'Someone tries to return something without a receipt.',
  'It is 3 a.m. and somebody is knocking.',
  'A character must cook dinner for someone they want to impress.',
  'A secret is hidden in plain sight in the opening scene. Reveal it.',
  'Two rivals are forced to work together for one afternoon.',
  'Someone wakes up somewhere unexpected.',
  'A character quits something dramatically, then has to come back.',
  'A small town hears a rumor about a famous visitor.',
  'Somebody is planning a surprise, badly.',
  'A character talks to their younger self. Or thinks they do.',
  'The last day before everything changes.',
  'An ordinary object turns out to be very important.',
  'Write the scene right after the credits.',
]

// Sammy Word day 1 = 2026-11-18.
export const promptFor = (day) => PROMPTS[(((Number(day) || 1) - 1) % PROMPTS.length + PROMPTS.length) % PROMPTS.length]
