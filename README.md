# Step Tracker

A step competition for a small group. Everyone opens one link on their iPhone, an iPhone Shortcut
sends each person's Health steps in, and the page ranks the group for the current competition.

- `index.html`: the page
- `config.js`: the database address and key (empty = demo mode)
- `schema.sql`: the database, run once in Supabase
- `update-2-social.sql`: run once after `schema.sql`; adds emoji and colour per person, reactions
  and the team goal. Until it is run the page works without those three.
- `update-3-stakes-rename.sql`: run once after update 2; adds the stakes line per competition and
  renaming a person.
- `update-4-photos.sql`: run once after update 3; adds a photo per person as their avatar.

## Rules the tracker follows

- One number per person per day, by the phone's local date. A new day starts at 0.
- A competition has a first and a last day; the total is the sum of the days in between.
- The Shortcut can only raise a day's number. Typing a number on the page replaces it.

## 1. Database (Supabase, free)

1. Create an account at supabase.com and a new project (any name, any region near you).
2. Open `schema.sql`, change the two codes on the `insert into settings` line (join code for
   everyone, admin code for you).
3. In Supabase: **SQL Editor** → **New query** → paste the whole file → **Run**.
4. **Project Settings** → **API**: copy the **Project URL** and the **anon / publishable key**
   into `config.js`. This key is meant to be public; the join code is what keeps strangers out.

A free project pauses after about a week without any activity. Daily syncs keep it awake.

## 2. Hosting (GitHub Pages)

Push this folder to a public GitHub repo, then **Settings** → **Pages** → deploy from the `main`
branch, root folder. The link is `https://<your-user>.github.io/step-tracker/`.

On each iPhone: open the link in Safari → **Share** → **Add to Home Screen**.

## 3. First run

1. Open the link, enter the join code and your name.
2. Open **Organiser**, enter the admin code, tap **This month**, then **Create competition**.
3. Send the link and the join code to the group.

## 4. The Shortcut (build once, share the link)

Build this in the Shortcuts app on one iPhone and name it **Step Sync**. Action names can differ slightly between iOS
versions.

1. **Text**: your name, exactly as on the tracker.
2. **Find Health Samples** where
   - Type is **Steps**
   - Start Date **is in the last 3 days**
   - Group By: **Day**
3. **Repeat with Each** item in *Health Samples*:
   1. **Get Contents of URL** (inside the repeat, above End Repeat)
      - URL: `https://<your-project>.supabase.co/rest/v1/rpc/log_steps` (plain text, no variables)
      - Method: **POST**
      - Headers: `apikey` = your anon / publishable key
      - Request Body: **JSON**
        - `p_code` (Text) = the join code, exact capitals
        - `p_name` (Text) = the *Text* from step 1
        - `p_day` (Text) = *Repeat Item*; tap the pill, pick **Start Date**, Date Format **Custom**,
          format `yyyy-MM-dd`
        - `p_steps` (Text) = *Repeat Item*; tap the pill, pick **Value**. Use type Text: a Number
          field does not offer Repeat Item.
4. **End Repeat**

Both `p_day` and `p_steps` must show as pills with the repeat icon. Typed letters, or the whole
*Health Samples* list, send the wrong thing.

Last action, after End Repeat: **Open URLs** with the tracker link. If the Shortcut has a
**Stop and Output** action, delete it, or Open URLs never runs.

Then in the Shortcut's details choose **Add to Home Screen**. That icon is how everyone opens the
tracker: one tap sends the latest steps and then shows the leaderboard. The page opens in Safari, so
each person joins there once with the join code and their name.

Check after the first run: the number on the tracker for today should match the Health app. If it
is higher (this can happen when an Apple Watch and the iPhone both count), add a **Source** filter
to step 2 so only one device is read.

To share: in the Shortcut's details turn on **Import Questions** for the Text in step 1 ("What is
your name on the tracker?"), then **Share** → **Copy iCloud Link**. Each person adds it, types their
name, runs it once and allows Health access.

### Running it automatically

Shortcuts app → **Automation** → **+** → **Time of Day** → pick a time, Daily → **Run Immediately**
→ choose **Step Sync**. Add one automation per time, for example 09:00, 13:00, 18:00 and 22:00.

Each run re-sends the last 3 days, so the first run after midnight locks in yesterday's full
count, and a missed run is caught up by the next one. The phone has to be switched on at the
scheduled time; a locked phone may wait until it is next unlocked to read Health data.
