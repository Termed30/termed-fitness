// A sample plan written for this app, so the app can be tried without a coach's PDF.
// Uses only exercises from the built-in library (with animations and German steps).

const W = (a, b = a, c = b, d = c) => ({ base: null, w: { 1: a, 2: b, 3: c, 4: d } });
const R = (a, b = a, c = b, d = c) => ({ 1: a, 2: b, 3: c, 4: d });

let n = 0;
const ex = (name, target, cues = []) => ({
  id: `demo-e${++n}`, name, target, targetNote: null, details: [], cues, video: null, altOf: null,
});

function section(day, i, kind, title, rounds, restSec, notes, exercises) {
  return { id: `d${day}s${i}`, n: i, kind, title, rounds, restSec, notes, exercises };
}

function warmup(day) {
  return [
    section(day, 1, 'warmup', 'Warm-up', R(2), 0, ['Ruhig und sauber bewegen, der Körper soll warm werden.'], [
      ex('Down Dog/Up Dog Flow', W('6')),
      ex('Hamstring Lengthen', W('8 per side')),
      ex('Bounce to Squat', W('8')),
      ex('Frontal Plank (on floor)', W('30 Seconds', '40 Seconds', '45 Seconds')),
    ]),
    section(day, 2, 'warmup2', 'Warm-up Abschluss', R(1), 0, [], [
      ex('Jump Rope', W('2 Minutes', '2 Minutes', '3 Minutes')),
    ]),
  ];
}

const breathing = (day, i) => section(day, i, 'breathing', 'Atmung', R(1), 0, ['Direkt nach dem Training, im Liegen.'], [
  ex('7-11 Breathing', W('3 Minutes')),
]);

export function demoPlan() {
  n = 0;
  const days = [
    { id: 'd1', n: 1, title: 'Workout 1', sections: [
      ...warmup(1),
      section(1, 3, 'plyo', 'Plyometrie', R(2), 45, ['Weich landen, kurz Bodenkontakt.'], [
        ex('Double Legged Pogo Jumps', W('20')),
        ex('Lateral Bounds (stick the landing)', W('5 per side')),
      ]),
      section(1, 4, 'circuit', 'Zirkel', R(2, 2, 3, 3), 60, ['Zwischen den Übungen keine Pause.'], [
        ex('Bodyweight Bulgarian Split Squats', W('8 per leg', '10 per leg')),
        ex('Eccentric Pushups', W('6', '8')),
        ex('Glute Bridge- Feet Up', W('12')),
        ex('Bodyweight Row', W('10')),
      ]),
      section(1, 5, 'core', 'Core-Finisher', R(2, 3), 45, [], [
        ex('Dead Bug', W('10 per side')),
        ex('Side Plank and Reach', W('8 per side')),
      ]),
      breathing(1, 6),
    ] },
    { id: 'd2', n: 2, title: 'Workout 2', sections: [
      ...warmup(2),
      section(2, 3, 'plyo', 'Plyometrie', R(2), 45, [], [
        ex('Forward Broad Jumps', W('5')),
        ex('Tuck Jumps', W('6')),
      ]),
      section(2, 4, 'circuit', 'Zirkel', R(2, 2, 3, 3), 60, ['Zwischen den Übungen keine Pause.'], [
        ex('Walking Forward Lunges', W('10 per leg')),
        ex('Wide Pushups', W('10', '12')),
        ex('Single Leg RDL', W('8 per leg')),
        ex('Glute Medius Raises', W('12 per side')),
      ]),
      section(2, 5, 'core', 'Core-Finisher', R(2, 3), 45, [], [
        ex('Bird Dog Hold', W('20 Seconds per side')),
        ex('Supine Leg Raises', W('10', '12')),
      ]),
      breathing(2, 6),
    ] },
    { id: 'd3', n: 3, title: 'Workout 3', sections: [
      ...warmup(3),
      section(3, 3, 'plyo', 'Plyometrie', R(2), 45, [], [
        ex('Lunge Jumps', W('6 per leg')),
        ex('Repeated Squat Jumps', W('8')),
      ]),
      section(3, 4, 'circuit', 'Zirkel', R(2, 2, 3, 3), 60, ['Zwischen den Übungen keine Pause.'], [
        ex('Reverse Lunge Knee Explosion', W('8 per leg')),
        ex('Pushup to Plank', W('8')),
        ex('Hamstring Bridge', W('10')),
        ex('Copenhagen Iso', W('20 Seconds per side', '25 Seconds per side')),
      ]),
      section(3, 5, 'finisher', 'Cardio-Finisher', R(1), 10, [], [
        ex('High Knees (in place)', W('30 Seconds', '40 Seconds')),
      ]),
      breathing(3, 6),
    ] },
  ];
  const count = days.reduce((s, d) => s + d.sections.reduce((t, x) => t + x.exercises.length, 0), 0);
  return {
    kind: 'training',
    version: 1,
    id: 'demo-1',
    title: 'Beispielplan',
    phase: 1,
    coach: 'Termed Fitness',
    client: '',
    motto: '',
    weeks: 4,
    preSession: 'Vorher 5 Minuten locker einlaufen oder Rad fahren.',
    demo: true,
    schedule: [
      { day: 'Montag', items: ['Total Body Workout 1'] },
      { day: 'Dienstag', items: ['30 Minute Light Jog'] },
      { day: 'Mittwoch', items: ['Total Body Workout 2'] },
      { day: 'Donnerstag', items: [] },
      { day: 'Freitag', items: ['Total Body Workout 3'] },
      { day: 'Samstag', items: ['30 Minute Light Jog'] },
      { day: 'Sonntag', items: [] },
    ],
    weeklyGoals: [
      { key: 'workout', label: 'Ganzkörper-Workouts', target: 3, min: 3, text: '3 Workouts pro Woche' },
    ],
    days,
    extras: [],
    extrasIntro: [],
    stats: { days: days.length, exercises: count, videos: 0 },
    fileName: 'Beispielplan',
    importedAt: Date.now(),
  };
}
