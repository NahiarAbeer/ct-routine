# BUET BME Live Routine: সাইট চালানোর গাইড

BME ক্লাসের CT, lab ও routine দেখানোর সাইট। বানিয়েছেন **Nahiar Abeer**, BME, BUET। গাইডটি December 2026-এর সংস্করণ অনুযায়ী লেখা।

এই গাইড দুজনের জন্য: যিনি সাইট চালাবেন, আর যে AI ভবিষ্যতে code বদলাবে। AI-কে দিলে আগে **অংশ 10** পড়তে বলুন।

## 1. এক নজরে

| কী | কোথায় |
|---|---|
| Live সাইট | https://bme-live-routine.pages.dev/ |
| পুরোনো ঠিকানা (এখনও চলে) | https://nahiarabeer.github.io/ct-routine/ |
| Hosting (Cloudflare Pages) | https://dash.cloudflare.com, project `bme-live-routine` |
| Code (GitHub) | https://github.com/NahiarAbeer/ct-routine |
| Database (Supabase) | https://supabase.com/dashboard/project/dmdwaoiiwnncfvgomnib |
| Google sign in | https://console.cloud.google.com/auth/clients?project=ct-routine |
| Admin-এর যোগাযোগ | সাইটের Privacy পেজে |

**কীভাবে চলে:** GitHub-এ file বদলালে Cloudflare Pages নিজে থেকে নতুন সাইট তুলে দেয়। পেজ খুললে সেটি Supabase থেকে CT ও routine আনে। CR Google দিয়ে sign in করে তথ্য বদলায়। কোনো নিজস্ব server বা build নেই, মাসিক খরচ ০ টাকা।

| File | কাজ |
|---|---|
| `index.html` | পুরো সাইট: design (CSS), পেজ (HTML) ও কাজ (JavaScript) |
| `supabase.js` | Supabase-এর library, version 2.121.0। হাতে বদলাবেন না |
| `privacy.html` | Privacy ও terms। Google sign in-এর জন্য দরকার, মুছবেন না |
| `buet-logo.png` | BUET logo, header ও browser tab-এ |
| `buet-icon.png` | একই logo সাদা পটভূমিতে, phone icon ও link preview-তে |
| `mood-happy.webp`, `mood-calm.webp`, `mood-worried.webp`, `mood-panic.webp` | Mishu-র চারটি mood। বদলাতে একই নামে নতুন ছবি তুলুন |
| `routine-2-2.webp` | Level 2, Term 2-এর ছাপা routine-এর ছবি, CT progress-এর আগে দেখায় |
| `logo.svg`, `logo.png` | আগের calendar logo, এখন ব্যবহার হয় না |
| `setup.sql` | শূন্য থেকে database বানানোর SQL। চালু project-এ চালাবেন না |
| `sw.js`, `manifest.json` | ফোনে notification দেখানো, আর Home Screen-এ app-এর মতো খোলা |
| `database-3-notifications.sql` | Notification-এর database অংশ। নতুন project-এ `setup.sql`-এর পরে চালাতে হয় |
| `database-4-notification-status.sql` | CR panel-এ "Sent to" দেখানোর অংশ। `database-3`-এর পরে চালাতে হয় |
| `push-function.ts` | Supabase Edge Function `push`-এর code, এটি notification পাঠায় |
| `README.md` | এই গাইড |

**মনে রাখুন:** design থাকে GitHub-এ, তথ্য থাকে Supabase-এ। Design বদলালে তথ্য মোছে না।

## 2. কোন সমস্যায় কোথায় যাবেন

| যা করতে চান | কোথায় | কে পারবে |
|---|---|---|
| CT, lab, routine, update, cancel | সাইটের CR panel | CR, Admin |
| CR যোগ বা সরানো | সাইটের Manage CRs | Admin |
| Admin বদলানো | Supabase SQL Editor | Supabase-এর মালিক |
| রং, লেখা, layout, font, logo | GitHub-এর `index.html` | GitHub-এর মালিক |
| Sign in-এর সমস্যা | Supabase ও Google Cloud | মালিক |

## 3. CR ও access

### CR যোগ করা

1. Admin হিসেবে sign in করুন, CR panel-এর নিচে **Manage CRs** চাপুন।
2. নাম ও Gmail লিখে **Add CR** চাপুন।
3. নতুন CR-কে সাইটের link দিয়ে **CR sign in → Sign in with Google** চাপতে বলুন। যে Gmail যোগ করেছেন, সেটি দিয়েই ঢুকতে হবে।

Supabase বা Google-এ আলাদা কিছু করতে হয় না।

### CR সরানো

**Manage CRs**-এ নামের পাশে **Remove** দুবার চাপুন। Database সঙ্গে সঙ্গে তার লেখার ক্ষমতা বন্ধ করে দেয়, সে sign in করা থাকলেও। তার আগে দেওয়া তথ্য থেকে যায়।

### নাম বা Gmail ভুল হলে

Remove করে আবার যোগ করুন।

### Admin বদলানো

সাইট থেকে ইচ্ছা করেই এটি করা যায় না। Supabase → **SQL Editor**-এ নতুন Admin যোগ করুন, Gmail ছোট হাতের অক্ষরে:

```sql
insert into public.crs (email, name, is_admin)
values ('new-admin@gmail.com', 'New admin', true)
on conflict (email) do update set is_admin = true;
```

নতুন Admin sign in করে **Manage CRs** দেখতে পাচ্ছেন কি না নিশ্চিত হয়ে **তারপর** পুরোনোজনকে সরান:

```sql
delete from public.crs where email = 'old-admin@gmail.com';
```

সবসময় অন্তত একজন Admin রাখবেন। কে কে আছেন দেখতে: `select * from public.crs;`

## 4. CR-এর নিয়মিত কাজ

| কাজ | বাটন | যা মনে রাখবেন |
|---|---|---|
| CT, lab test, viva, project | Add a CT, lab or project | CT number নিজে বসে। AM/PM দেখে নিন। Topic আলাদা করতে `;` দিন |
| পুরো সপ্তাহের routine | Weekly routine table | Course চেপে ঘরে ঘরে চাপুন, শেষে Save week |
| এক দিনের পরিবর্তন | Change one day | 9:30-এর মতো অন্য সময়ের ক্লাসও এখানে বসে |
| ক্লাস বা lab বাতিল | Cancel a class | CT-র card আলাদা, CT পিছালে সেটিও edit করুন |
| নিজের ভাষায় খবর | Write an update | সর্বোচ্চ 200 অক্ষর, শেষ তারিখের পর নিজে সরে যায় |
| নতুন term | Current term | পুরো ক্লাসের জন্য বদলায়। প্রতি term-এর তথ্য আলাদা থাকে |

**নতুন term শুরুর checklist:** Current term বদলান → নতুন CR যোগ ও পুরোনো CR সরান → Weekly routine table বসান → CT যোগ করুন → Drive link ঠিক আছে কি না দেখুন।

পরিবর্তন সবার ফোনে প্রায় এক মিনিটে পৌঁছায়।

## 5. Code বদলানোর নিরাপদ নিয়ম

1. GitHub থেকে সর্বশেষ `index.html` নামান, একটি copy আলাদা রাখুন।
2. VS Code-এ বদলান। একবারে একটি জিনিস।
3. Double click দিয়ে browser-এ খুলে দেখুন। **Google sign in শুধু live সাইটে কাজ করে।**
4. https://github.com/NahiarAbeer/ct-routine/upload/main -এ file তুলে **Commit changes** চাপুন।
5. এক-দুই মিনিট পর সাইট খুলে **Ctrl+F5** চাপুন।

**ভেঙে গেলে:** GitHub-এ `index.html` → **History** → আগের ভালো version → সেই file নামিয়ে আবার upload করুন। Supabase-এর তথ্যের কিছু হবে না।

`index.html`-এর JavaScript নাম দেওয়া অংশে ভাগ করা, যেমন `// ---------- Class card ----------`। Line number বদলে যায়, তাই **Ctrl+F** দিয়ে নিচের নামগুলো খুঁজুন।

## 6. কোনটি বদলাতে code-এ কী খুঁজবেন

### Announcement (উপরের লাল update)

| যা বদলাবেন | খুঁজুন |
|---|---|
| রং, আকার, ফাঁক | CSS-এ `#notice, #x-preview` |
| "class is cancelled" লেখাটি | `function noticeLine` |
| কোনটি আগে দেখাবে | `function showNotice` |
| কতক্ষণ দেখাবে | `openCancels` (বাতিল ক্লাস) ও `openUpdates` (CR-এর লেখা) |
| পেজে জায়গা | HTML-এ `<section id="notice" hidden>` |
| CR-এর form | `id="update-form"` ও `id="cancel-form"` |

রং বদলানোর উদাহরণ, শুধু `background` বদলান:

```css
#notice, #x-preview { ... background: #7a0c12; ... }
```

লেখা বদলানোর উদাহরণ, `noticeLine`-এর ভেতরে:

```js
: c.course + " class is cancelled";
```

**200 অক্ষরের সীমা বাড়াতে তিন জায়গা একসঙ্গে বদলাতে হবে:** HTML-এ `maxlength="200"`, JavaScript-এ `countText200`, আর database-এ (এখানে 300 উদাহরণ):

```sql
alter table public.updates drop constraint updates_text_check;
alter table public.updates add constraint updates_text_check check (char_length(text) <= 300);
```

### Routine-এর layout

| যা বদলাবেন | খুঁজুন |
|---|---|
| ছকের রং, ঘরের মাপ | CSS-এ `.grid` |
| ছকের গঠন (student ও CR দুটিরই) | `function weekTable` |
| কোন সপ্তাহ, তারিখ, Table বা List | `function fillGrid`, `function weekListDay` |
| CR-এর ছক | `id="week-form"`, `function tapBox`, `const weekDays` |
| Period-এর সময় | `const hours = [8, 9, 10,` |
| কোন কোন দিন | `const weekDays`, `const dayShort`, আর HTML-এ `id="c-day"` |
| আজকের ক্লাস ও lab-এর তালিকা | `function showClass` |
| বিকেল 5টার নিয়ম | `function dayToShow`-এ `now.getHours() < 17` |
| ক্লাস 50 ও lab 170 মিনিট | `const slotEnd` |
| এক দিনের form | `function slotBox` ও `id="class-form"` |

**Routine যেভাবে জমা থাকে:** `routine` table-এ প্রতি term-এর প্রতি দিনে একটি row। `weekday`: 0 = রবিবার, 6 = শনিবার। `slots`-এ তালিকা:

```json
[{"time":"09:00","course":"Math 213","room":"ECE-1104","group":"","teacher":"Farid Sir"},
 {"time":"14:00","course":"BME 206","room":"","group":"A1","teacher":""}]
```

`group` ফাঁকা মানে সাধারণ ক্লাস, `A1` / `A2` মানে ওই section-এর lab, `All` মানে দুই section-এর lab একসঙ্গে। CT slot-এর `course` হলো `CT`। **নতুন layout এই গঠনটি মেনে চললে পুরোনো তথ্য ঠিক থাকবে।**

**নতুন section (যেমন B1) যোগ করতে:** code-এ `"A1"` লেখা সব জায়গা দেখুন: `groupText`, `showClass`, `weekTable`, `w-groups`, `slotBox`, `add-lab`, আর CSS-এ `data-group`।

### অন্যান্য

| যা বদলাবেন | খুঁজুন |
|---|---|
| CT card-এর design | `function ctCard`, CSS-এ `.ct` |
| CT, lab, viva, project-এর রং | CSS-এ `--c:` |
| Mishu বিড়ালের আঁকা | HTML-এ `id="mascot"` |
| Mishu কখন চিন্তিত হবে | `function mishuMood` (72 ঘণ্টা, 6 topic) |
| Mishu-র পেছনের রং | CSS-এ `.chill` |
| Course ও syllabus | `const curriculum` |
| Google Drive link | `class="resources"` |
| Font | CSS-এ `body`-র `font-family` |
| Logo | `buet-logo.png`, `buet-icon.png`, আর HTML-এ `<header class="top">` |
| সাইটের নাম | "BUET BME Live Routine" খুঁজুন: `<title>`, `id="title"`, `function show`, `privacy.html` |
| Dark mode ও light mode-এর সব রং | CSS-এর শুরুতে `:root` |
| কোন তারিখ থেকে CT শূন্য থেকে গোনা হবে | `const termStart`। নতুন term শুরু হলে সেই term-এর তারিখ যোগ করুন |
| প্রতি subject-এ কয়টি CT (progress bar) | `const ctsPerCourse` |
| ছুটির chill mode-এর তারিখ | `const chillDays` |
| Default routine-এর ছবি | `const routinePictures`। নতুন term-এর ছবি তুলে তার নাম যোগ করুন |
| Credit (নামে Facebook link আছে) | `class="credit"` |
| কত ঘনঘন নতুন তথ্য আনবে | `setInterval(refresh, 60000)` |

## 7. Database

| Table | কী আছে |
|---|---|
| `crs` | CR ও Admin: `email`, `name`, `is_admin` |
| `settings` | একটি row, এখনকার `term` (যেমন `2-2`) |
| `cts` | CT, lab test, viva, project |
| `routine` | সাপ্তাহিক routine |
| `one_day` | এক দিনের পরিবর্তন। `slots` null মানে সেদিন ক্লাস নেই |
| `cancelled` | বাতিল ক্লাস ও lab |
| `updates` | CR-এর লেখা খবর |

**নিরাপত্তার নিয়ম (Row Level Security):**

- `crs` ছাড়া সব table সবাই পড়তে পারে।
- শুধু `crs`-এ থাকা Gmail দিয়ে Google sign in করা মানুষ লিখতে পারে।
- `crs`-এ CR শুধু নিজের row দেখে। শুধু Admin সবাইকে দেখে, যোগ করে ও সরায়।
- কে বদলাল (`edited_by`) তা database নিজে লেখে।

**কখনও RLS বন্ধ করবেন না।** বন্ধ করলে যে কেউ সব তথ্য বদলাতে পারবে।

**Backup:** প্রতি term-এর শেষে Supabase → **Table Editor** থেকে প্রতিটি table CSV হিসেবে export করে রাখুন। Free plan-এ নিজে থেকে backup-এর ভরসা করবেন না।

## 8. Google sign in-এর সেটিংস

| কোথায় | কী থাকতে হবে |
|---|---|
| Google → Clients → JavaScript origins | `https://nahiarabeer.github.io` (sign-in Supabase হয়ে যায়, তাই নতুন ঠিকানা লাগে না) |
| Google → Clients → Redirect URIs | `https://dmdwaoiiwnncfvgomnib.supabase.co/auth/v1/callback` |
| Google → Audience | In production |
| Google → Branding | home page, `privacy.html`-এর link, domain |
| Supabase → Auth → Providers → Google | Enabled, Client ID ও Secret |
| Supabase → Auth → URL Configuration | Site URL: `https://bme-live-routine.pages.dev/`; Redirect URLs: `https://nahiarabeer.github.io/ct-routine/` |

**সাইটের ঠিকানা বদলালে** (নতুন domain বা GitHub নাম): Supabase-এর Site URL বদলান, পুরোনো ঠিকানা Redirect URLs-এ রাখুন, আর `index.html`-এর `og:image` বদলান। **নতুন Supabase project নিলে:** Redirect URI, আর `index.html`-এ `supabase.createClient`-এর ঠিকানা ও publishable key বদলান, তারপর `setup.sql` চালান।

### Notification কীভাবে চলে

CR কিছু save করলে database একটি message `push_queue`-তে রাখে। প্রতি মিনিটে database দেখে কিছু জমা আছে কি না, থাকলে `push` function সেটি সব ফোনে পাঠায়। ২০ সেকেন্ডের মধ্যে Undo করলে কিছুই যায় না।

| কখন যায় | কখন যায় না |
|---|---|
| Class বা lab cancel হলে, আবার চালু হলে | Syllabus বা বানান বদলালে |
| নতুন CT, lab test, viva, project | Weekly routine বা এক দিনের routine বদলালে |
| CT-র তারিখ বা সময় বদলালে, CT মুছলে | পাঠানো update পরে edit করলে |
| CR নতুন update লিখলে | অন্য term-এর তথ্য বদলালে |
| CT-র আগের রাত ৮টায় | |

CR panel-এর **Notifications** অংশে দেখা যায় কতটি ফোনে গেছে। "Sent" মানে Google বা Apple message-টি নিয়েছে, কেউ পড়েছে কি না তা নয়। Update শুধু CR সরাতে পারেন: CR panel → **Your updates → Delete**।

নতুন Supabase project নিলে: `setup.sql`, তারপর `database-3-notifications.sql` ও `database-4-notification-status.sql` চালান (`database-3`-এর শেষের দিকের project ঠিকানাটি বদলে)। এরপর Edge Functions-এ `push` নামে function বানিয়ে `push-function.ts`-এর code বসান, **Verify JWT** বন্ধ রাখুন, আর একবার Test চাপুন। Signing key function নিজেই বানায়। তখন সবাইকে আবার Turn on চাপতে হবে।

## 9. সমস্যা ও সমাধান

| সমস্যা | সম্ভাব্য কারণ | সমাধান |
|---|---|---|
| "Could not load" বা "Offline" সবার ফোনে | এক সপ্তাহ কেউ না খোলায় Supabase থেমে গেছে | Supabase dashboard → **Resume project** |
| শুধু একজনের ফোনে | তার internet | Internet দেখে refresh |
| "is not on the CR list" | ভুল Gmail, বা যোগ করা হয়নি | Manage CRs-এ Gmail মিলিয়ে নিন |
| "Not saved. You may no longer be a CR" | তালিকা থেকে সরানো, বা sign in-এর মেয়াদ শেষ | Sign out করে আবার sign in। না হলে Manage CRs দেখুন |
| Google পেজে `redirect_uri_mismatch` | Redirect URI মেলে না | অংশ 8-এর ঠিকানা মিলিয়ে নিন |
| Google-এ `invalid_client` বা sign in শেষ হয় না | Secret ভুল বা মুছে গেছে | Google-এ নতুন secret বানিয়ে Supabase-এ বসান |
| Sign in-এর পর অন্য পেজে যায় | Site URL ভুল | অংশ 8-এর Site URL বসান |
| নতুন design দেখা যাচ্ছে না | Browser-এ পুরোনো copy, বা build চলছে | 2 মিনিট পর Ctrl+F5। GitHub → **Actions** দেখুন |
| পেজ ফাঁকা বা বাটন কাজ করে না | Code-এ ভুল | F12 → **Console**-এর লাল লেখা copy করুন, দরকারে আগের version ফেরান |
| ভুল সময়ে CT | AM/PM ভুল | CR panel-এ Edit |
| একজন notification পায় না | Allow দেওয়া হয়নি, battery saver, বা Messenger-এর ভেতরে সাইট খোলা | Chrome-এ খুলে Turn off করে আবার Turn on |
| কেউই notification পায় না | `push` function-এ ভুল | Supabase → Edge Functions → `push` → **Logs** দেখুন |
| "Today" বা countdown ভুল | ফোনের তারিখ বা time zone ভুল | ফোনে automatic date & time চালু করুন |

## 10. AI-কে দিয়ে কাজ করানো

AI-কে এই গাইড ও GitHub project-এর link (বা `index.html`) দিন, তারপর এটি লিখুন:

```text
Read the guide first, especially section 10, then index.html.
I want to change: [কী বদলাতে চান]
Do not change anything else. Tell me which parts you changed,
how to test it, and whether the database must change.
```

### Rules for the AI assistant

This part is in English so that any AI tool can follow it exactly.

- Stack: one static `index.html` with plain HTML, CSS and JavaScript. No framework and no build step. Cloudflare Pages (project `bme-live-routine`) deploys every push to `main`; GitHub Pages still serves the old address. Supabase stores the data. Keep it this way unless the owner asks.
- Get the current `index.html` from GitHub before editing. Older copies may be out of date.
- Many students use low-end phones. Design for 360px width first, keep pages light, and keep buttons at least 44px tall.
- Data flow: `load()` reads all tables, `useRows()` fills `terms`, and `setTerm()` points `cts`, `routine`, `oneDay`, `cancelled` and `updates` at the current term. `tick()` redraws every second. `refresh()` reloads every 60 seconds on the student screen.
- Every change by a CR must go through `save(job, text, undo)`, and each write inside it through `must(query)`. `must` detects writes that the database silently refused.
- Screens are switched only with `show(name)`. Screen ids: `student`, `login`, `home`, and forms whose ids end in `-form`. Add any new screen to the list inside `show`.
- Put user text on the page with `textContent` or `make()`, never `innerHTML`.
- Keep the `slots` JSON shape in section 6 so existing routines keep working.
- `cts.at` is text in local time, such as `2026-12-27T15:00`. It has no time zone.
- Never disable Row Level Security, never give `anon` write access, and never put a `service_role` or `sb_secret_` key in any file. The `sb_publishable_` key in `index.html` is meant to be public.
- Notifications: triggers on `cts`, `cancelled` and `updates` write to `push_queue`; `pg_cron` calls the Edge Function `push`, whose code is `push-function.ts`. A trigger error must never block a save. Never expose `push_phones`, `push_queue` or `push_keys`, and never print the private key.
- For database changes, write a small new SQL file and also update `setup.sql`. Never drop a table that holds live data.
- Keep the credit "Made by Nahiar Abeer, BME-24, BUET" with its Facebook link, `privacy.html` and its link.
- Test before publishing: page loads signed out, CT countdown, routine table, A1/A2 labs, sign in, add/edit/delete/undo a CT, the weekly routine table (tap, erase, labs, save, undo), cancel a class, write an update, Manage CRs, 360px width, and no errors in the console.

## 11. দায়িত্ব অন্যকে বুঝিয়ে দেওয়া

Nahiar না থাকলে সাইট চালাতে তিনটি জায়গার access লাগে। Password share না করে প্রতিটিতে নতুনজনকে সদস্য হিসেবে যোগ করুন:

1. **GitHub:** repository → Settings → Collaborators।
2. **Supabase:** organization → Team → invite, role Owner।
3. **Google Cloud:** `ct-routine` project → IAM → নতুনজনের Gmail, role Owner।
4. **সাইটের Admin:** অংশ 3-এর SQL।

নতুনজন সব জায়গায় ঢুকতে পারলে `privacy.html`-এর যোগাযোগের email-ও বদলান।

## 12. যা কখনও করবেন না

- Supabase-এর secret key, database password বা Google Client Secret কারও সঙ্গে, কোনো AI-এর সঙ্গে বা GitHub-এ share করা।
- চালু project-এ `setup.sql` চালানো।
- না বুঝে SQL-এ `drop`, `truncate` বা শর্ত ছাড়া `delete` চালানো।
- Admin না রেখে শেষ Admin-কে মুছে ফেলা।
- GitHub repository-র নাম বদলানো। এতে সাইটের link ও sign in ভেঙে যাবে।

## 13. জানা সীমাবদ্ধতা ও ভবিষ্যতের কাজ

- **PWA:** Home Screen-এ app-এর মতো রাখা ও internet ছাড়া খোলা। এখন internet ছাড়া শুধু খোলা থাকা পেজে শেষ তথ্য দেখায়।
- **ছকের period:** 8:00 থেকে 4:00, এক ঘণ্টা করে। অন্য সময়ের ক্লাস কাছের ঘরে বসে।
- **CT-র দৈর্ঘ্য:** জমা থাকে না, তাই শুরুর সময় হলেই "is over" ধরে।
- **একটি section:** সাইটটি একটি ক্লাসের জন্য। একাধিক batch-এর জন্য প্রতি table-এ `batch` column লাগবে।
- **GitHub, Supabase ও Google-এর মেনু** ভবিষ্যতে বদলাতে পারে। নাম না মিললে কাছাকাছি নাম খুঁজুন বা তাদের documentation দেখুন।
