# RepLock design

- `prototype/index.html`: clickable prototype of the app at iPhone 13 size (390 × 844), native iOS look, kg units. Open it in any browser; on a phone it fills the screen.
  - Screens: Today, Templates (splits builder, programs, template editor, exercise picker), workout logger (set rows, rest timer, Log set, progression hint, warm-ups), History (calendar, workout detail), Progress (weekly sets per muscle, exercise charts, records), Settings, Calculators (plates, 1RM), workout summary.
  - Lock Screen: a simulated Lock Screen with the Live Activity from `Widget/Sources/LockScreenWorkoutView.swift`: prev/next exercise, pause/resume, Log set, −1/+1 rep, rest countdown with −15/+15/Skip, and a "Rest over" alert.
  - Both the logger and the Lock Screen call the same in-page engine, like `WorkoutSessionController` does in the app.
  - Templates, history and weights are sample data. Use "First launch" to see the app with no data (no preloaded programs).
- Published copy: https://claude.ai/artifact/HKBH5S11SQDb2srTrk6CsP
