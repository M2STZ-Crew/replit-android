# Changelog

Versions follow `MAJOR.MINOR.PATCH`. **Version 2 is the new design** (24 Dec
2026: "the whole new UI revamp is the version 2 of the app"). The release that
first had it, 1.12.70, counts as 2.0.0 and 1.12.71 as 2.0.1, so the one after
them is 2.0.2; phones and GitHub still show those two under the number they
were released with. Until then the app matched the backend (`replit-backend`),
which stays on 1.12.x: MINOR tracks the Master Context generation, v12. The
build number after `+` is the CI run number; since 1.12.37 nothing shows it —
the version alone names a release everywhere.

---

## v2.0.18 — 2 January 2027 — Directions that start indoors, and end with the fire

The second part of what the check of the whole system found. What a fire's place is worth,
where a merged fire went and a status that changed meanwhile need the server's v1.12.75;
with an older one the app is as it was.

**RepLiT comes from Google Play only**

- The file from the download page has ended (2 January 2027: "end it. and remove that
  download page also, because we are in google play now!"). GitHub publishes no app file
  any more, and Firebase sends the team none.
- **A phone that still runs the file says "This RepLiT is outdated"** on its home page, with
  a button to Google Play ("can you detect if the app is still in apk?"). A copy knows by
  itself which one it is, without internet. × puts the message away until RepLiT starts
  again, and it blocks nothing. Google Play's copy and iPhones never show it.
- Google Play cannot install over the file, so the message says to uninstall it first. It
  waits while the phone holds a report that is not sent yet: uninstalling would delete it.
- "Check for updates" shows the same way there, in three steps.
- RepLiT no longer downloads or installs anything, and no longer asks for the permission to.

**Coordinators and crews**

- **"I am going" inside a building shows the map at once.** The page stayed empty until the
  phone had found itself, which can take minutes there. Now it says "Finding your
  location…", shows the fire and the way from where the phone last was, and after 20
  seconds what helps. The turns start with the first real position.
- **The directions end with the fire.** The voice went on leading to one that was out,
  rejected, or none at all. It says so now, once, and the page does too. From that moment
  the phone no longer shares where it is. A fire that was joined to its neighbour is
  followed there.
- "GPS signal lost" no longer stands over the whole way on a phone whose clock is wrong.
- **"Place comes from a fake-GPS app"** on a fire's card, its page and its reports.
- **Accept and Reject go by what is true now.** The page asks every 6 seconds, and a fire
  that has got further meanwhile is shown before it can be rejected.
- "Need water" and the other calls are asked for again when they are pressed, if the phone
  could not load them before. One pressed twice rings once.
- An alert that arrives late, because the phone slept, no longer rings for a fire that is
  over.
- The post-incident report asks for no names of victims. The keyboard no longer comes
  back by itself after a truck, a driver or the equipment was picked.
- The page of the personal email says how long to wait before another one.

**Everyone**

- **A tapped alert opens what it is about**, also with a slow server, or says "Could not
  open it".
- **"Do you see it too?" waits** while somebody is writing a report of their own.
- Neighbours are asked by where they are. A place older than half an hour is no longer
  sent while the app is closed.
- The live line gives up after 15 seconds without an answer and tries again. It could stand
  still until the app was closed.
- **Logging out without internet ends the phone's alerts** as soon as it is connected
  again (`AlertsEnd`), and never takes longer than ten seconds.
- Changing a name or birth date that the National ID was checked with asks first, since the
  ID is then checked again.
- Sign-ins stay out of Google's backup, and off the next phone.
- On an iPhone a saved report survives an update of the app.
- The dot for where you are is drawn for a position that does not say how exact it is.

## v2.0.17 — 2 January 2027 — The app says when nobody was reached, and where to call

The user asked for a check of the whole system on 31 December 2026, to find what goes wrong
before it goes wrong in a fire. These are the app's most serious findings, fixed. Most
need the server's v1.12.74; with an older one the app is as it was.

**Somebody who reports a fire**

- **"Call 911 now", when no fire station could be reached**, and once more when none has
  answered within 6 minutes: on the report's page, with the button to call, and as an
  alert. It said "Responders notified" under a green tick, whether anyone had heard it or
  not.
- **The place is exact, or it says so.** A phone that gives only its approximate location
  put a fire up to 2 km away, in the next city, as "Location locked". The app looks again,
  asks for the exact location, and otherwise shows a map to set the place by hand
  (`PlacePinScreen`). The same where there is no GPS at all.
- **A camera or a location that was refused** is no dead end any more: both pages have
  "Call 911", the hotlines, and the way to the phone's Settings.
- **A saved report goes out with the app closed.** Android sends it once there is signal
  (`ReportJob`); only the open app did, though the page said "It sends itself". On an
  iPhone the page says to keep the app open.
- **A report that has waited for an hour asks "Is it still burning?"** before it goes, and
  the stations read when it was written. It rang them as a fire that started now.
- **"No connection since 2:32 PM"** stands on a report's pages, which went on saying the
  last thing they knew.
- **No button waits for ever.** With signal bars but no answer, every request ends after
  25 seconds, one with a photo after 75, and a report is saved on the phone after 30.
- A report counts as sent only once the server has made a fire of it.
- When the only crew can't come after all, the page no longer says "On the way".

**Coordinators and crews**

- **Alerts that are off are said**, in red on Duty and Queue, with the way to the setting:
  notifications refused, this alert's sound off, "Do not disturb", a phone on silent, or
  one that can't get alerts at all. It read "incidents arrive here with a sound".
- **"No connection since 2:32 PM. New incidents cannot reach you."** over every tab. The
  lists stood still and said that nobody needed them.
- **"I can't go"**, until the arrival. With nobody else going, the fire's stations are
  alerted again. Going to a second fire says that it leaves the first.
- **The second crew keeps its way.** "Navigate" and "I'm at the scene" were gone as soon
  as the first crew had arrived.
- **How exact a fire's place is, and when it was written**, on its card, its page and its
  reports.
- A fire whose neighbour has just reported it too can't be rejected without a look at the
  new report.
- Sharing the position starts again after the app was closed on the way, also for a
  coordinator who is going; and it is the time of the GPS fix that goes with it, so a phone
  without GPS no longer stands still as if it were new.
- A new fire's card looks again for a photo that comes after the alarm.
- A post-incident report begins with the own organization's people only.
- Changing the personal email asks for the password.

**Less data.** The map's layers come from the phone at once, and are sent again only when
they have changed.

## v2.0.16 — 31 December 2026 — The app opens without internet

Seen while testing on 31 December 2026: opened without internet, the app stopped at
"Could not load your account". The hotlines were all it offered, though the phone had
everything a report needs. Asked about it, the user chose: "Yes, in 2.0.16".

- **The app opens with the account the phone remembers** when the server can't be
  reached, or hasn't answered within 6 seconds. The map says that there is no signal, SOS
  works, and the report is saved on the phone and sends itself. Behind it the app goes on
  asking (`AccountCheck`): with the same account it simply goes on; with another role, or
  a suspended organization, it starts again with that. A phone nobody has signed in on
  still shows the sign-in page and the hotlines.
- **LIVE and RUN say when they couldn't load.** Without a signal they said "Nothing under
  way" and "No run", as if they knew. Now they say so and offer Try again, like Queue and
  Duty.
- **A weak signal signs nobody out.** A sign-in has to be renewed every hour, and when
  that failed for want of a signal the app took it for over. Only the server's own no
  ends it now.
- **A sign-in that is over leads to the sign-in page**, also when it ends behind the map.
  The app stayed open there and could send nothing until it was started again.
- **What the server has against the account costs no report.** A saved report was thrown
  away when the account had been opened on another phone meanwhile, and one being sent went
  with the form. Both wait on the phone now. The sign-in page says that one is waiting,
  and it goes out after signing in.
- **The first report after an hour goes out at once.** Its sign-in had to be renewed
  first, and Send had to be pressed again. The same for a National ID and for the photo
  of a declined report.
- **A testing account's report stays among the testing accounts**, whoever signs in next
  on the phone.

And three small faults, seen while testing v2.0.14 and v2.0.15.

- **The SOS page fits a short phone.** At 360 × 640 the tab bar covered half of "Only for
  real emergencies"; in Tagalog nearly all of it, and a part even at 375 × 667. The words
  keep their size and the button takes the room left, its face never under 90 px. Only
  where even that doesn't fit, with large text on a small phone, does the page scroll.
- **The map's credit keeps clear of the handle of its list.** On a 360 px phone, and with
  larger text on wider ones, they touched. There a name stands at either end now.
- **Tagalog: "Ikinukuha ka ng tulong"** heads the page of a report. It read "Pinapadalhan
  ka ng tulong", which says that help is already being sent.

## v2.0.15 — 31 December 2026 — "On the way" only once a crew has left

Seen on 31 December 2026, in the test fires for v2.0.14: a coordinator accepted a report,
nobody had left yet, and the citizen already read "Responders are on the way".

- **An accepted report says that it is being checked** until a crew leaves: "A responding
  organization is checking it", as Live tracking and Your reports already said. No one
  should wait for a truck that was never sent. The page turns to "Responders are on the
  way" by itself.

## v2.0.14 — 31 December 2026 — A street by its name, in full

Seen on 28 December 2026, in the first whole test fire on the live system: the camera
called a street in Pasay "GXWP+MC9", and the map cut a long name short.

- **No code for a street any more.** Where Android knows no street it answers with a
  Plus Code. Six screens looked a place up by themselves, and the camera, the report form
  and two of a unit's incident pages showed the code. They all ask `PlaceNames` now: it
  takes the road in the answer behind the code, or says the barangay and the city.
- **A look-up that failed is asked again** after half a minute, not only once the app
  has been closed. A photo taken before the phone knew the place gets its street on the
  report form.
- **A long name stands in full**, on a second line if it must be: the street on the map,
  the camera and the report form, and a crew's name on its map.
- **The report form fits very short phones**, in Tagalog too, where it scrolled: there its
  back button stands beside the title, as on the camera.
- **The map's location button never lies under the drawer.** On a short phone, or with
  Android's display size set to large, half of it was hidden.

## v2.0.13 — 27 December 2026 — Your own city's fires first

RepLiT will soon have stations in more than one city, and a new fire alerted every one
of them, wherever it was. Asked on 27 December 2026, the user chose: a fire alerts its
own city's stations and those of a city less than 1 km away; the neighbouring cities
join when help is needed; until then they see it "without a sound". Server v1.12.69
chooses whom an alert goes to. This is what the crews' screens show of it.

- **A fire of another city stands apart.** Queue and Duty have it under "In other
  cities", after the station's own, with its city on the card ("In Makati"). It is not in
  the counts, nothing on the map comes up for it, and LIVE does not open on it by itself.
  They can open it and go all the same; its page says that nearer stations were alerted
  first.
- **Once it needs this station it is one of its own**: it rings, moves up and is counted,
  and the map goes to it with its card. Whoever goes to one, or whose organization
  acknowledged it, has it among their own too.
- **BFP's Queue asks for an alarm level only for the fires that alerted the station.** The
  others' requests stand last under "Alarm Escalations", where any BFP coordinator can
  still answer them. Two fires of another city that overlap are left to its stations.
- Nothing changes with an older server, or when the server cannot say whom a fire
  alerted: then every fire is everyone's, as before.

## v2.0.12 — 27 December 2026 — Every stage of a fire is heard, in its own voice

From 27 December 2026: "the sound isn't responsive to every cycle (especially in
notification and in the app itself). and make the notification strictly on the
lifecycle only (please hear the voices to match their sound specifically on that
function only". With server v1.12.65.

- **A recording plays for what it says, and for nothing else** (`AlertSound`, the
  server's table). A second crew on its way said "Nearby incident" to whoever had
  reported the fire; a call for help, a request for water and a "no" from BFP rang as
  a new fire. An alert without a recording of its own now only vibrates, in two
  shorter beats, and the answer to a map change is only in Notifications.
- **Each alert is heard to its end.** A new one cut off the recording of the one
  before, so of Report acknowledged, On route and On scene within a few seconds only
  the last was heard. It now waits for its turn (`Ringer`), its vibration and its
  banner with it. The banner of a fire's next stage takes the place of the one before.
- **With the app closed too.** RepLiT shows its alerts itself (`AlertService.kt`)
  where Firebase did, with the same words, icon and tap. They wait for each other, and
  those about a live fire say that they are alarms: a phone with Android's
  notification cooldown plays an alert within a minute of the last one at 30% of the
  volume, and one right after that not at all, unless it is an alarm. "Do not disturb"
  keeps RepLiT quiet as before. If an alert cannot be made this way, Firebase shows it.
- **Whoever was alerted to a fire near them hears that it is out**, and the page that
  asked "Do you see it too?" says so. It went on asking for as long as it was open, and
  again whenever an old alert was opened. It now also finds out by itself that a fire was
  not confirmed or was joined to another, which no alert says.
- **That page opens once.** Whoever is near a fire is alerted every minute until they
  answer, up to ten times, and with the app open each alert opened the page again on top
  of the last. Each is still heard.
- **A tapped alert opens its own page.** With the app closed, and their last report not
  closed with Done, a tap on "Is there a fire near you?" showed how that old report had
  ended: it came up with home, over the page the alert had opened. Whatever a tap opens
  now waits for home and lies on top of it (`AppStart`), for crews too.
- **The same from several alerts at once.** Android bundles them, and a tap on its
  bundle opened the app and nothing more, with every alert in it gone. RepLiT's alerts
  now have a bundle of their own, and a tap on it opens the newest (`AlertTap.kt`).
- **An alert opens once.** After an alert had started the app, its page came up again
  whenever Android had closed RepLiT and it was opened later, even after "Ignore". So
  did Check for updates after a tap on "The update is downloaded". And a coordinator's
  incident lay there twice: Back led from it to the same page again.
- **A report whose fire is over holds no new one back.** Whoever had not closed their
  last one with Done, saw the next fire and took its photo was led back to the old
  report by Send, and the photo was gone. The server refuses a second report only while
  the first is live.
- **An iPhone hears each stage, and sooner.** No push reaches it, so the open app read
  its inbox every 15 seconds and rang once, for the newest item. It now reads the
  moment the server says that a fire changed, and rings for each stage in its order.
- No rings go out from a fire that is over, on its own page and on the neighbour's.
- The channel "Other notifications" is gone. It said "Nearby incident" for whatever
  this phone had no channel for; that now vibrates.
- "Android release", run by hand on another branch, builds an APK to try out and
  sends it to nobody (docs/ci-release.md).

## v2.0.11 — 26 December 2026 — Zooming a map goes by the fingers; risk zones wait until they are turned on

From 26 December 2026, with a video: "we need to check the zooming in and zooming
out because it bugs. please fix and make the risk zone aren't open in default".

**Maps**

- **A pinch does what the fingers do, and ends when they do.** After some quick
  pinches the map went gray until another page was opened. It slid a whole screen
  away as the fingers left it, began with a leap, and turned with every pinch. It
  now goes along from the first few pixels, stays where it is let go, and turns
  only when it is twisted on purpose.
- **Fingers that rest on the map first, or move slowly, zoom it too.** They were
  taken for a long press, and the map did nothing until they had left it.
- **A map that follows you keeps the zoom you give it.** Every position from the
  GPS put the old one back, and a pinch often ended following. Dragging the map
  still ends it, with one finger or with two.
- **One finger zooms as well**: tap, then press and slide up or down. It had to
  begin within a quarter of a second, and no images came for it. Two taps zoom in
  by a level, also while the map turns.
- All 14 maps are one widget now, `AppMap`, which does every zoom itself.
  `flutter_map` only drags the map with one finger and flicks it on.

**Risk zones** are off when a map opens, for everyone, and come with their chip.
The crews' maps load the outlines of the barangays (1.3 MB) only then.

**The circle turns on the button that was pressed.** While "Reject this incident"
was on its way it turned on ACCEPT, "Keep them separate" turned it on MERGE, and
anything pressed on a live fire turned it on "Hold for fire out" as well. The
other buttons now only wait.

## v2.0.10 — 26 December 2026 — Scrolling from a button that is held is only a scroll; maps fill sooner

Found while 2.0.9 was checked on two emulators.

- **A scroll no longer marks a fire out.** In v2.0.9 a finger that started on
  "Hold for fire out" and scrolled the page left the hold running, and a second
  later the fire was out, with the finger long off the glass. Flutter tells a long
  press nothing when a scroll takes its touch over. "Hold to reject" and the SOS
  circle had the same fault wherever their page scrolls; the circle opened the
  camera. The hold now ends when a scroll takes over, and always when the finger
  lifts. The tests had scrolled 40 px at once; they now move as a finger does on
  a phone, which starts to scroll after 8.
- **Maps fill sooner.** Every image of a map had a connection of its own: opening
  directions made 159, and the map stayed black for 4 to 10 seconds. All maps now
  share a few that stay open, the page on top comes first, and what has left the
  screen is no longer waited for. Every version before has this.
- **A map no longer stays black after a weak signal.** An image that did not come
  was never asked for again. Now it is, for as long as it is in view, and without
  a signal an older copy on the phone is shown.
- The photo in the report form no longer blinks when something on the page is
  ticked, and the waves of the SOS circle fade out above the words under it, which
  cut them off.

## v2.0.9 — 26 December 2026 — The app moves and answers the touch; a new fire comes up with its photo; fire risk in three colours

Goes with backend v1.12.63, which must be live first. From 25 December 2026:
"please improve the ux of the app itself (the animations of it)", with a video of
a tab bar, and what was chosen from the suggestions after it. The same for
citizens, responders and coordinators.

**SOS**

- **The button beats three times faster**, and two waves leave its edge with
  every beat. On the SOS page the whole circle beats, in time with the one in the
  bar.
- **While it is held the phone hums**, barely at first and stronger towards the
  end, under a tone that rises and ends in two bells as the camera opens. Silent
  mode and Do Not Disturb keep the tone quiet; the phone's own touch feedback
  setting is in charge of the hum. iOS gives apps no such vibration, so an iPhone
  ticks, faster and faster.
- Found on the way, in every version up to 2.0.8: a thumb that drifted 3 mm lost
  the hold, and on a phone with "Remove animations" on it was over after a tenth
  of a second instead of two. Neither sent anything, since a photo has to follow.
  The hold now takes two seconds on every phone and lets a thumb wander.

**Motion**

- **A finger can slide along the tab bar.** The pill follows it, with the tab's
  name over it, and letting go opens the tab. The bar looks as it did, and a tap
  works as before.
- **A report shows how far it is.** SEND REPORT turns into a check, the circle
  fills and counts up, and each step ticks itself off as crews accept, set off
  and arrive. The numbers jumped.
- **Lists glide.** A new fire slides in and glows once, and a row that moves up or
  down glides to its new place.
- **The map flies** to you or to a fire, where it jumped, and a new fire drops in.
- **Pages flow.** A tab comes in from the side it is on, and a row grows into the
  page it opens.
- A phone set to remove animations shows none of this.

**A new fire on a crew's map**

- With the map open it glides to a new fire, and a card comes up with the photo,
  the place, the time and what the citizen wrote. While someone moves the map or
  has a list open over it the map stays, and the card has "Show on map". Several
  come one after the other. None comes up on the way to a fire or at one.

**Vibrations**

- **The same feel everywhere:** a tick for a tab, a switch or a choice, a firm tap
  for a main button, two beats when something was sent, a buzz when it was not.
- **Each alert has its own rhythm**, so a crew can tell it with the phone in a
  pocket: three long ones for a new fire and all other news; two short and one
  long when someone at a fire asks for help (FC-6, FC-7, FC-8, or a higher
  alarm); four even ones when BFP raises the alarm. A channel's vibration is fixed
  once it is made, so those three voices have new channels.
- **"Fire out" and "Reject" are held for a second** in place of "Are you sure?". A
  screen reader or a keyboard still gets the question.

**Fire risk in three colours**

- High is red, medium orange and low yellow, for every barangay where people live
  ("high = red, medium = orange, low = yellow"). Maps no longer say "High fire
  risk (estimate, not from BFP)"; the Help center, and Map credits for crews, say
  whose estimate it is. Low doesn't mean safe.
- A double tap on a coloured area zooms in, as it does everywhere else on the map.

## v2.0.8 — 25 December 2026 — The map lists every incident, the nearest first; the phone asks one question at a time

- **"What's happening" takes the place of "Active areas near you".** The map's
  list names every incident on it, wherever in Metro Manila, the nearest first
  ("we need what's happening, so include all of the incidents on that but with a
  proper sort nearest to furthest"). Each row says how far it is and how old. The
  1.5 km limit is gone.
- With no location the newest comes first, and the list says how to get the
  nearest first. The location card then says "Location off" and a tap on it opens
  the phone's settings; back from them the map goes to where you are.
- More than three incidents scroll, so the map keeps half the screen. Pulled down
  from its top the list folds away, as the sheet always did.

Found while 2.0.7 was checked, and older than it:

- **A question the phone never showed no longer hangs the app.** Android shows one
  permission question at a time and answers a second one at once, with nothing.
  On a first start RepLiT asked for notifications, and for the location from the
  map, its blue dot and the alerts, all in the same second. After "Don't allow"
  the map could say "Locating you" for ever, the camera could say it was refused
  without having asked, and SEND REPORT could wait until the app was restarted.
  Every question now waits for the one before it, and whoever needs the location
  hears the same answer.
- SEND REPORT gives up on a phone that does not answer after 30 seconds and says
  so, and its messages stand above the button instead of on it.
- After a no, only something that needs the location asks again: SOS, directions,
  a tap on the location card. A map that opens by itself does not, since Android
  shows the question twice at most.

## v2.0.7 — 25 December 2026 — The app no longer waits for the GPS chip, which could freeze it

- **A rare freeze is gone.** While 2.0.6 was checked, the coordinator's app
  stopped for good some seconds after it was opened ("RepLiT isn't responding").
  With every position the location plugin also asked Android for the GPS chip's
  raw messages, on the thread that draws the app; when the phone's location
  service got stuck, that thread waited for it. Every version before this one can
  do that. geolocator_android 5.3.0 asks for those messages only for the altitude
  above the sea, which RepLiT never wants (geolocator issue 1795). It also no
  longer crashes when Android answers a permission twice.
- 5.3.1 is left out: it raises androidx.core as well, and nothing here needs that.
- **After "Accept and go" the page leaves with its buttons busy.** For half a
  second they looked ready to press again.
- **A closed incident says once who can read its CIAR.** The card under it says
  when the CIAR was locked, in the words of the record it opens.

## v2.0.6 — 25 December 2026 — An escalation and a fire code say what they are; news of a fire no longer covers its page

Goes with backend v1.12.62, which must be live first.

- **Six recordings, in English and Filipino**, in the language each person has
  chosen. All of these played the fire alarm until now:
  - *Fire escalation request*, to BFP's coordinators when someone asks for a
    higher alarm.
  - *Fire escalated*, to the crews and coordinators on the fire when BFP raises
    it, and to whoever asked when BFP approves.
  - *Fire code*, for the codes that ask for help: FC-6 water, FC-7 more units,
    FC-8 casualty.
- The rest as before: FC-1 to FC-5, and a raised alarm on a citizen's phone, only
  vibrate; a request BFP declines is the fire alarm.
- Android fixes a channel's sound when the channel is made, so each recording has
  a channel of its own. The server names them only to phones with 2.0.6 or later;
  an older app keeps the fire alarm.

Found trying 2.0.5 with practice fires:

- **LIVE opens on the fire right after "Accept and go".** For some seconds it said
  "No incident is live", until the lists had caught up.
- **The accept window says the place once.** The small line over "Accept Near A.
  Mabini St. ...?" is the fire's status now, no longer its place a second time.
  "Go to ...?" and "Close as declined" likewise.
- **News of a fire no longer covers that fire's own page.** On a citizen's report
  it lay over Done for some seconds. The report, Live tracking and a fire's
  details show the news themselves, so nothing comes up over them. LIVE and a
  responder's fire say it at the top for six seconds, beside Back, and a tap
  sends it away. It rings and vibrates as before, and news of another fire still
  comes up with Open.
- **LIVE says FIRE OUT once the fire is out**, or CLOSED when it was rejected or no
  fire was found, and offers only its details. Behind "File the report now?" it
  said "Nobody going yet" and offered "I am going".
- **The answer to a request made on scene** (water, equipment, backup) opens that
  fire. Its Open did nothing.

## v2.0.5 — 25 December 2026 — One look for every row and page

"Look at that bell icon, it is too big. Why the design is inconsistent?"

- **Profile's bell is as big as every other icon**: 20 px on a 40 px square.
  One Figma frame (CIT-14) draws that single bell at 40 px with no square, and
  the app had copied it. Where a frame and the app's own rows disagree, the rows
  win now. Email and Mobile have the edge and the arrow of the rows under them.
- **Notifications, Your reports, Help center, Change password, Edit profile, the
  phone check and the signed-out hotlines look like the other pages.** Figma has
  no frame for most of them, so an older layout had stayed: Back beside the
  title, capitals, bigger squares, form fields of their own. They now have Back
  on its own line, the title under it, and the same rows, fields, empty lists
  and errors as the rest.
- **Your reports** says "Fire out" once instead of twice, every status label is
  as big as the next, and a report that ended without a fire is gray.
- **Edit profile**: Gender was drawn in the phone's own font, and the date and
  gender boxes were not as tall as the others.
- **Ten icons had a thin crack through them**, "Send a test alert" among them:
  the font draws them in overlapping pieces, and phones left a hairline between
  the pieces. Each is one outline now.
- The last old icon squares are gone: a place on the map, the camera's location
  card, a waiting report, "trucks here". Duty's four counters look like the ones
  on Runs.
- Tests now hold every row of Profile and every page it opens to this one look.

Found trying 2.0.4 with two practice fires in Pasig:

- **Directions no longer say "You are off the route" to someone who starts more
  than 35 m from a road**, in a yard or on a lane no car can use. The phone
  asked for the same route every 8 seconds, and said "Route updated." each time.
  It asks again only once they have moved away from where it asked last.
- **A fire's barangay and city are said once.** The server puts them in the
  fire's name since November, and staff pages added the phone's own words for
  them: "Near M. H. del Pilar St., Santo Tomas, Pasig · Pasig". Every page now
  takes the street, the barangay and the city from the server, and the phone
  looks them up only for a fire outside Metro Manila. A citizen's page of a fire
  is headed by its street alone, and the directions' panel says the place once.
- **A long name is never cut.** "Bilibid Viejo St. corner Progreso St., Brgy 391,
  Quiapo" lost its barangay on narrow phones, on the maps' lists, the queue,
  Duty, My decisions, the overlap page and "Your report is live": the part that
  tells it from the fire across the street. Rows take the lines they need, and a
  button with such a name grows.
- **A hydrant without a name is told apart by its distance.** Nearly every
  hydrant has only its city, so a water source added to a report went into the
  CIAR as "Pasig City". It is "Fire hydrant, 225 m from the fire" now, and the
  list to pick from says "Fire hydrant" once in each row. (What the server fills
  in by itself changes with server 1.12.61.)
- **The language sheet closes at once.** It stayed open until the server had
  saved the choice, however slow the signal, and the Profile tab behind it kept a
  Back button that led nowhere.
- The drawings of every screen now use fire names as the server sends them.

## v2.0.4 — 25 December 2026 — Hydrants are Unverified, Functional or Non-functional; map layers for all of Metro Manila; shorter texts; Rate RepLiT

From the four things asked on 25 December 2026. Goes with backend v1.12.60,
which must be live first.

- **Hydrants and fire tanks have three statuses, no percentage.** Gray is
  Unverified, as all of them are at first; blue with a check is Functional; red
  with a slash is Non-functional. A Fire Volunteer or BFP coordinator or
  responder checks one on site with "Check this hydrant", and the check counts
  for six months. At a fire, "Used a hydrant?" asks "Did it work?": the answer
  goes in the report and the CIAR, and on every map. A river or pond is
  Accessible or Restricted. Citizens still see where water is, never whether it
  works; "Nearest water" leaves out a Non-functional one.
- **The map's layers cover all of Metro Manila.** Hospitals, fire stations and
  police stations are layers of their own, off at first. Risk zones now also
  draws the barangays outside Pasay at high fire risk by an estimate, lighter
  than Pasay's own list and with a dashed edge. While one is in view the map
  says "High fire risk (estimate, not from BFP)" under its card, and so does a
  tap on it. Open basketball courts join the shelters, marked "No roof"
  wherever a shelter is named.
- **Places are dots until zoom 15**, and nothing below 14, so a map of some
  4,500 places stays readable and quick.
- **Rate RepLiT** opens RepLiT's page on Google Play: a row in every Profile, and
  a sheet after a citizen's report has ended and after a fire is out for the
  crews. Only in Google Play's copy of the app, never while a fire waits or is
  under way, at most every 90 days, and never again once Google Play was opened.
- **225 texts are about 40% shorter**, in English and Tagalog ("cut off filler
  words"). The location notice Google requires, consents, the fire safety steps
  and every warning before something is deleted stay as they were.
- **"Back to queue" after a coordinator finds no fire** opens the Queue; it
  opened LIVE.

## v2.0.3 — 25 December 2026 — SOS is free after "no fire found"; steady location sharing; the right city; "citizen"

What trying 2.0.2 turned up, from the report to the CIAR, with the practice
accounts on two phones. Goes with backend v1.12.59, live before it, which
also frees the SOS of phones that still have an older app.

- **SOS works again after a report is closed as "no fire found".** The page
  after SOS did not know that ending: it stayed on "Getting you help, 60 %",
  with no Done, and SOS led back to it for up to 12 hours. It now says "No
  emergency found", that responders checked the place, and has Done. Track it
  live hands over to it at once, Your reports says "No fire found", and the
  fire's own page says the same. The server sends such a report as `rejected`
  with `declined_at` beside it; `residentStatus` reads the two together.
- **A responder's location sharing keeps running in the background, whatever
  was opened before.** Every map's blue dot opened a position stream of its
  own, and the phone hands every later caller the stream already open: with
  Map opened before "I am going" there was no foreground service, so sharing
  stopped when the app was left; with Map opened during a run, the notice
  "Sharing your location with command" stayed after it. The dot now reads the
  app's one stream (`LivePosition`), and lets go of it with the map. This
  completes the fix of 1.12.69.
- **The right city.** The phone's address lookup names the nearest address it
  knows, which near a border can be across it: P. Zamora Street, Pasay, listed
  Manila's hotlines. "My city", and every "street, city" the app writes, now go
  by the 17 cities' own borders, bundled with the app (30 KB), so they work
  without data too. All 1,712 barangays fall in their own city, the ten EMBO
  barangays in Taguig. Outside Metro Manila the lookup's word stays.
- **"File the report" opens right after fire out.** Fire out takes the
  incident off LIVE, and the page that asked went with it, so the button did
  nothing; the report could only be opened from the Queue.
- **"Citizen" instead of "resident"** in every line, English and Tagalog
  ("mamamayan"), as asked on 25 December. Records already locked keep their
  words, and the code keeps its names.
- Also: Duty said a responder must wait for a Coordinator or Admin to
  acknowledge first, but they may go at once; a route is "via Tramo Street",
  no longer "via 1, Tramo Street"; a responder still on the way when another
  unit finds no fire reads that sharing has stopped.
- 27 pictures nothing used are gone.

## v2.0.2 — 24 December 2026 — Coordinator screens, maps and directions follow the new design; the six-part CIAR

Stage 4 of the Figma overhaul (REPLIT – MAIN), in dark and light, English
and Tagalog, shipped with the Admin console's redesign. Goes with backend
v1.12.57 (scene profile, six-part CIAR, corrections, requests an Admin
answers or passes on, water levels), which must be live first.

- **Closing an incident** (COO-12 to COO-14d). The Post-Incident Report adds
  smoke colour, sound and visual signs, the water used (filled in from the
  readings taken at the fire, and editable) and the backup that arrived.
  After sending, one screen follows the CIAR: waiting for the other teams,
  being written, attached, or stopped with the report safe. The incident
  closes when it is attached.
- **Incident record**: the CIAR in its six parts, five built from the
  records and the sixth written by AI, read only, with any correction an
  Admin added shown above it, and the PDF. Incident records lists every fire
  and where its CIAR stands. Its dates are in Philippine time whatever the
  phone is set to, as the record's own lines are.
- **Responders** (COO-22): who is active, who has not signed in yet and who
  is deactivated, with who is on a run. Adding one asks for a first name and
  a surname, and shows the sign-in address made from them; the first password
  is shown once.
- **Water resources** (COO-19): on the map with a water layer on, the list
  under it is the 20 nearest sources within 1 km, nearest first, with their
  status and level. A source opens its details; Fire Volunteer and BFP
  Coordinators add one with a pin on the map, for an Admin to approve. No
  level is asked when adding: levels come only from the crew that drew the
  water. "Map layers" is a sheet with a switch for each of the ten layers.
- **Route choice is back for Coordinators** (COO-09): after "Accept and go"
  they pick the road, then Start. Responders still start driving at once. A
  walk to a shelter and a drive to a hydrant look and work the same way.
- **Directions** (COO-10, RES-06) open on the next streets instead of the
  whole way. New: "GPS signal lost" after 15 seconds without a fix, with the
  way ahead in grey; a clear card when no road was found; the full alarm
  level; turn arrows from the icon family. A drawer never covers your own dot
  or Back. The turn banner always shows the whole street name.
- **Every map with a drawer opens with its place in the part you can see.**
  Track it live opened with the fire hidden under the sheet until a truck
  moved, and put the "reported from" dot over the flame.
- **LIVE** (COO-11), the alarm request (COO-20d), "Is there a fire?", the
  fire codes drawer (its heading and Close stay in view; a code that could
  not be recorded says so there), the merge screen (COO-06, COO-07), the fire
  report before accepting (COO-04), Profile, What you can do and My decisions
  (COO-15, COO-16), and Affiliate registration are redrawn.
- **One look for every short message, confirmation and loading state**: a
  message stands at the bottom for 4 seconds, an error for 10 or until it is
  closed; confirmations are sheets, not dialogs. The skeleton rows are only
  where Figma draws them.
- **No word is cut or broken** on a phone as narrow as 360, in either
  language: buttons, list titles, the progress rail and count tiles make
  room, and tiles in a row are equally tall.
- **Tagalog**: about 440 new lines, among them what each fire code means and
  the confidence measures. A crew's screens keep "fire out", as on the radio.
- **Metro Manila, the rest of it**: shelters no longer say "OUTSIDE PASAY"
  and give their own city instead, and the staff maps open where the phone
  last was, else on all of Metro Manila.
- Also fixed: controls that did nothing for a screen reader; the status bar's
  icons on light screens; the camera and photo viewer, dark in both themes;
  the dark smudge in the loading shimmer in light; SOS now sinks a little
  while it is held.
- Kept on purpose where Figma differs: escalation still says "Ask BFP to
  raise it"; the CIAR is "usually under a minute" (Figma: 10 seconds); a
  staff member's own report opens the incident they work (COO-23b); the
  alarm status banner stays on top; the resident's "Getting you help" keeps
  its circle; "Agricultural" stays out of Structural; the driving panel
  still folds by itself after 3 seconds.
- For the next person: new shared pieces are `toast.dart`, `spinner.dart`,
  `skeleton.dart`, `whole_words.dart`, `map_cards.dart`, `sheet_grip.dart`
  and `openInView` (you_are_here.dart). The four `*_shots_test.dart` files
  draw every screen and are skipped in CI.

## v2.0.1 (released as 1.12.71) — 17 December 2026 — Responders and Coordinators follow the new design; on-scene requests, decline on scene, Runs

Stage 3 of the Figma overhaul (REPLIT – MAIN, 07 · Responder and 06 ·
Coordinator), in dark and light. Goes with backend v1.12.56 (decline on
scene, each unit's own arrival, on-scene requests, water readings, runs),
which must be live first. Against an older server the app keeps the old
"I'm at the scene" confirm, offers no decline, and shows no Runs or request
tiles: it offers only what the server sends (`declined_at` on an Area).

- **Responder screens redrawn from Figma**: Duty and its incident cards
  (RES-01), the brief with who acknowledged it and when (RES-03, RES-04),
  directions, the field map with "Around you" and the distance to the fire
  (RES-11), Profile with Voice directions (RES-13), what a responder may do
  (RES-14), and the Alerts bell and loading rows shared with the
  Coordinator. The alarm level shows while the fire burns (RES-09) and drops
  once it is out (RES-10).
- **Coordinator screens redrawn from Figma**: the queue's incident cards
  (COO-01), the area decision, and Live with the on-scene grid (COO-11c).
- **"Is there a fire?"** (RES-06, RES-08, COO-17). "I'm at the scene" asks a
  fire team first. Arrived marks the unit on scene (its own arrival time,
  kept by the server) and goes straight to what is burning; a unit that
  already said there is a fire is not asked again.
- **Decline on scene** (RES-15 to RES-17, COO-21). A fire team that finds no
  fire sends a short decline report: a category (prank, already out, wrong
  address, other), what they found, and an optional photo taken in the app
  (the camera file is deleted once read). A missing part is said beside it
  (RES-15v); the final yes is a red button (RES-16); the receipt's Back to
  Duty ends the run (RES-17). The incident closes as Declined, the fourth
  step of the lifecycle rail; no Post-Incident Report or CIAR follows.
- **On-scene requests** (RES-18, COO-20, COO-11c). Once a fire type is set, a
  unit or Coordinator on scene asks their own Admin for water (an amount),
  equipment (in their words) or backup (an agency), with an urgency. The
  tile says when it is sent and who on the team asked; "Request sent to your
  Admin" shows over the screen for a few seconds (COO-20e). These four asks
  replace the FC water, backup and alarm codes in the field actions; the
  codes drawer keeps FC-6 and FC-7. A medical unit gets equipment and backup.
- **"Used a hydrant?"** (RES-11). After drawing water, a unit picks the
  source (nearest first) and how much is left, in 5% steps, for the CIAR's
  water record.
- **Runs** (RES-12) replaces Report in the responder's nav bar: this month's
  runs, how many reached the fire and how many were stood down (the counts
  filter the list), then every run by month, newest first, in Manila time.
  A run opens its brief; a practice run says so. "Report a fire" moves onto
  the field map's sheet, as Figma RES-11 draws it.
- **Hotlines "My city"** lists 911 and the person's own city's rescue, fire
  and police lines, for the 11 Metro Manila cities whose own website gives
  them (checked 17 December 2026): Caloocan, Las Piñas, Malabon,
  Mandaluyong, Manila, Marikina, Pasay, Pasig, Quezon City, Taguig and
  Valenzuela. The city is the one picked under "Change city", else the one
  the phone was last in. Makati, Muntinlupa, Navotas, Parañaque, Pateros
  and San Juan say no verified lines yet, rather than a guess. Pasay's
  disaster line is now the DRRMO Command Center, 0917-867-2263, as
  pasay.gov.ph gives it today; (02) 8833-8534 is gone from the list. The
  national list is seven numbers.
- **Icon font**: adds "route" (Voice directions). Rebuilt with
  `tool/symbols/build_font.py`; every other icon keeps its code point.
- Kept on purpose where Figma differs: the escalation tile says "Ask BFP to
  raise it" (Figma: "Your Admin asks BFP"), because an alarm request goes to
  BFP's Coordinators directly, as Alarm level does.

## v2.0.0 (released as 1.12.70) — 17 December 2026 — The Citizen app follows the new design; roll call and "Fire looks out?"

Goes with backend v1.12.55 (roll call, help requests, fire-out votes), which
must be live first. Against an older server the app keeps the one-choice
"I am safe" answer and shows no fire-out vote: it offers only what the
server sends.

- **Every Citizen screen is redrawn from the REPLIT – MAIN Figma file, in
  dark and light**: splash, sign in, create account, check your email,
  opened on another phone, the map and its sheet, incident detail, report a
  fire, getting you help, live tracking (and its closed state), the nearby
  alert and its answers, hotlines, guides, profile with its language and
  theme sheets, reporting paused, delete my account, and the nav bar.
- **Map sheet states**: loading is three skeleton rows with Figma's shimmer;
  no reports is Figma's empty card ("No incidents right now"); a failed load
  is a danger alert with a Try again button that reloads the list. The sheet
  keeps a three-row height on phones 700 px tall or more, so its top does not
  jump between states.
- **Roll call.** The nearby alert offers the answers the server sends: I am
  safe, I need help, I am not in the area. "I need help" sends the phone's
  location. The Coordinator and the units on scene get a help alert with the
  number masked (tap to show), Call and Show on map. Coordinator LIVE and the
  responder's run show the safety roll call counts.
- **"Fire looks out?"** Residents within 100 m of a fire that has units on
  scene can say whether it looks out. The Coordinator and responders see the
  votes as a fire-out signal; votes never close a fire.
- **RepLiT now says Metro Manila, not Pasay City** (17 Dec 2026: "replit is
  now in metro manila, change every 'barangay 76' or 'pasay' wordings"):
  About RepLiT, the Help center line, the staff dashboards ("Real-time
  incidents across Metro Manila"), the Coordinator map ("Monitoring Metro
  Manila"), the responder's "Metro Manila now", the incident fallback place,
  and the organization-suspended messages (no longer naming Barangay 76).
  Before its first GPS fix the map now shows all of Metro Manila (zoom 11)
  instead of Pasay. Real names stay: the Pasay fire and police stations on
  the map and the Pasay City CDRRMO hotline. Tagalog follows.
- **The icon font carries Figma's last two icons**: the alarm level badge and
  banner draw "sensors" (was a megaphone), and both Language rows draw
  "menu_book". Rebuilt from Material Symbols Rounded with
  `tool/symbols/build_font.py`; every other icon keeps its code point.
- New shared pieces: `AppCheckbox` (Figma 381:159), `EmptyState(card: true)`
  (Figma 385:453), `TextLink(icon:, padding:)`, `ProximityMap`, and
  `MapMarkerKind.help`.
- Kept on purpose where Figma differs: first and last name stay side by side
  at sign-up; no mobile number at sign-up while SMS codes wait (Edit Profile
  keeps it); "the responding team" instead of "Captain"; "Fire reported near
  you"; the map sheet keeps "Active areas near you · Within 1.5 km".
- Not in this release: the Task Force alarm levels (Figma marks them "not in
  the app yet"); guide loading, empty and error states (the guides are built
  into the app, so those states cannot happen); the tutorial, whose Figma
  frames are a copy of the current app.

## v1.12.69 — 15 December 2026 — Responders' location sharing runs as a foreground service

Goes with backend v1.12.54; no server change. Found filming Google Play's
foreground-service (location) video on an Android 15 emulator.

- **A responder's location sharing now runs as Android's foreground service,
  with its ongoing "Sharing your location with command" notification, and
  keeps going in the background.** After "I am going" the app said "Sharing
  your location", but Android showed no notification and the service never
  entered the foreground, so sharing slowed down or stopped once RepLiT left
  the screen. geolocator hands a second caller the position stream that is
  already open and ignores that caller's settings. The map's stream
  (`LivePosition`) was always open first, since "I am going" opens the
  directions, so `ResponderTracker`'s foreground-service settings were
  dropped. It has been so since at least v1.12.26.
- **`LivePosition` is now the only code that opens a position stream.** It
  gained `startSharing()` / `stopSharing()` and a `positions` stream.
  While sharing, the stream is precise (best accuracy, a fix every second)
  and, on Android, a foreground service with the RepLiT status-bar icon; it
  stays open when the app is paused. Directions opening or closing during a
  response no longer restart it, so the notification does not flicker.
  Stopping goes back to what the open screens need, or closes the stream.
- **If Android refuses the foreground service,** sharing goes on without it
  while the app is open, as before, and the service is tried again the next
  time RepLiT comes to the front.
- `ResponderTracker` listens to `LivePosition.positions` and posts on its
  five-second beat as before. A `start()` overtaken by `stop()` (sign-out
  during the location question) no longer starts sharing afterwards.
- **Google Play uploads by CI** (`play-upload.yml`, `play-promote.yml`,
  `.github/scripts/play_publish.py`). When "Android release" succeeds on
  `main`, its Play bundle goes to Play's open testing with the release's
  "What's new" and is sent for review; "Google Play to production" (Run
  workflow) moves the newest open-testing release to production. The sign-in
  is Workload Identity Federation, limited to this repository's `main`: no
  key file. Inactive, with a notice, until the repository variables
  `PLAY_WIF_PROVIDER` and `PLAY_SERVICE_ACCOUNT` are set
  (docs/play-release.md, "Automatic upload"). The doc's App access, Data
  safety and permission notes now match v1.12.67 and later.
- Tests: a fake that caches streams the way geolocator does
  (`responder_test.dart`), background and directions cases,
  `v1_12_69_test.dart` pinning that only `LivePosition` opens a stream, and
  `play_upload_workflow_test.dart` for the upload workflows.

## v1.12.68 — 14 December 2026 — "Allow" opens Android's "Allow all the time"

Goes with backend v1.12.54; no server change. Found filming Google Play's
background-location video on an Android 15 emulator.

- **"Allow" on "Fire alerts with the app closed" now reaches Android's "Allow
  all the time" page.** RepLiT asked for it through geolocator, which puts
  `ACCESS_BACKGROUND_LOCATION` in the same request as the location RepLiT
  already had. Android 11 and later ignore such a request without showing
  anything; the log says "For SDK 30+ apps requesting
  android.permission-group.LOCATION, background permissions must be requested
  alone after foreground permissions are already granted". So the notice's
  Allow did nothing, and only residents who found the setting themselves had
  closed-app alerts. v1.12.63 and earlier asked the same way. Now
  `ClosedAlerts` asks for while-in-use location first (geolocator, as before)
  and then for "All the time" alone (`permission_handler`'s
  `Permission.locationAlways`, which requests only the background
  permission on Android 10 and later). If Android will no longer show its
  page (declined twice), the app's page in Settings opens instead.
  `permission_handler` declares no permission of its own; the manifest is
  unchanged.
- **The app sends its location as it opens** (`LocationBeacon.startOpen`):
  at once on start and on every return to the front, unless a report went in
  the last 2 minutes, then every 5 minutes as before. The first report used
  to wait 5 minutes after every return, so a resident who opened RepLiT for a
  minute was never located, and the sign-in's own report could lose the race
  with the map's location question. A failed report waits for the next beat.

## v1.12.67 — 14 December 2026 — Fire alerts with the app closed; staff on Google Play

Goes with backend v1.12.53; no server change. Google Play's production access
was granted after the closed test (14 Dec 2026).

- **Fire alerts with the app closed, in both copies** (14 Dec 2026: "the
  corroboration is the main feature of replit"; answered "Restore the
  original"). `ACCESS_BACKGROUND_LOCATION` is back, and with it the
  closed-app reports v1.12.63 had (`LocationBeacon`: every 15 minutes through
  WorkManager while closed, every 5 minutes while open), so "Do you see it
  too?" reaches residents within 100 m of a new report again with RepLiT
  closed. Opening a fire still checks where the resident is (v1.12.66).
- **RepLiT's notice comes before Android's question** (`ClosedAlerts`), as
  Google Play requires for location in the background: in Play's own words,
  "RepLiT collects location data to enable fire alerts near you and "Do you
  see it too?" checks, even when the app is closed or not in use", what it is
  for, and that it is never used for ads. The map shows it once, after
  location is allowed while in use; Profile's "Fire alerts with the app
  closed" shows it whenever the resident wants. Android asks only after
  Allow; Not now asks nothing.
- **Coordinators and responders sign in to Google Play's copy** (14 Dec:
  "they will not download a separate app such as the apk"). `WebOnly` refuses
  only Admins again, in both copies. The responders' location foreground
  service (`FOREGROUND_SERVICE_LOCATION`) is declared in both copies again, so
  a dispatched responder's location keeps going with the screen off.
- **Google Play's copy asks Google Play for updates** (14 Dec: "if they
  press the update button" it goes to Google Play; answered "Ask Google
  Play"). `PlayUpdates` uses Play's in-app updates (`in_app_update`): "There's
  a new update!" shows only once Play has the new version for that phone, and
  UPDATE opens Play's own update screen. Check for updates asks Play too. A
  copy Play did not install is told it cannot reach Google Play, with a
  button to RepLiT's Play page.
- **The APK page's copy can be moved to Google Play** (answered "Move them to
  Play"). When a release's `latest.json` says `switch_to_play`, its update
  sheet explains the switch (open Google Play, Uninstall then Install there,
  sign in with the same email and password; the account and reports stay)
  and still offers "Update without Google Play" for phones without it. CI
  writes `switch_to_play` from the repository variable `PLAY_SWITCH`, to be
  set only once Google Play has a version staff can sign in to; until then
  the APK updates itself as before.
- **Update notes in general words** (14 Dec: "put the description of the
  updates in a general way like "bug fixes..."" ; answered "General for
  users"). What people read — the update sheet, the GitHub release, Google
  Play's What's new — is the pull request's "What's new" in plain words, or
  "Bug fixes and improvements." without one. This changelog keeps the
  details.

---

## v1.12.66 — 27 November 2026 — A fire's alert checks where you are

Goes with backend v1.12.53; no server change.

- **Opening a fire checks where you are** (27 Nov 2026: "check the location of
  the user first ... when someone submits a report"; answered "Check when an
  alert is opened"). Android lets a closed app read the location only with
  "All the time", so RepLiT checks it the moment a resident opens a fire's
  alert: a fresh fix, asking for location while the app is in use if it is
  not allowed yet. Within 100 m of a fire that is still going, the fire's page
  leads with how close it is and what to do, with Call 911. Without location,
  it says how to allow it.
- **Neither copy asks for location "All the time"** (answered "we need to
  unite it"): the APK page's copy drops it too, with Profile's "Fire alerts
  with the app closed". The 100 m "Do you see it too?" alert still goes to
  phones that sent their location in the last 30 minutes. A closed-app task an
  older APK scheduled is cancelled when the app next starts.

---

## v1.12.65 — 27 November 2026 — Google Play's copy is for residents

Goes with backend v1.12.53; no server change.

- **Google Play's copy opens residents only** (answered "go with the
  safest"). A coordinator or responder signing in there is signed out and
  told to use the RepLiT app from the link in their welcome email, the way an
  Admin is sent to the web console (`WebOnly.playStaff`). Google's reviewers
  get a resident account that opens all of it, and nobody reviewing can act
  on a real fire or see a reporter's details.
- **No location foreground service in Play's copy**: it names a permission
  nobody defines instead of `FOREGROUND_SERVICE_LOCATION`
  (`foregroundLocationPermission`), so Play needs no declaration or video for
  it. Only a dispatched responder's tracking used it.
- **The APK page's copy is unchanged**: coordinators and responders work there
  as before.
- **Confirm your email is centred** (27 Nov: "it is not centered"): on the
  full screen after sign-up, the title with its +10%, the text, the button and
  "Wrong email? Start over" are one block down the middle of the space above
  the hotline, as Log out is; it scrolls only when it does not fit. The sheet
  from Profile reads from the left, as before.

---

## v1.12.64 — 27 November 2026 — Google Play's copy without "All the time"

Goes with backend v1.12.53; no server change.

- **Google Play's copy does not ask for location "All the time"** (answered
  "Leave it out for now"). Play reviews that permission strictly and wants a
  video for it, so its copy names a permission nobody defines instead
  (`backgroundLocationPermission` in `android/app/build.gradle.kts`), and
  Profile does not show "Fire alerts with the app closed". Its fire alerts
  use where the phone was when RepLiT was last open (under 30 minutes).
- **The APK page's copy is unchanged**: it still offers the closed-app alerts.

---

## v1.12.63 — 26 November 2026 — LIVE before I AM GOING; Terms

Goes with backend v1.12.53.

- **An organization not going sees the fire, not its controls** (answered
  "Info + 2 buttons"). Its LIVE panel shows the status, progress, fire type and
  Incident details, with I AM GOING and CLOSE. Alarm level, fire codes and Mark
  fire out appear once it is going; BFP's alarm level shows anyway.
- **The fire type waits for the first team on scene** and reads so until
  they fill it in; only a team going may.
- **No card per unit** in the panel (answered "Remove it"): the title counts
  them and the map shows them.
- **Terms** in Profile, and no read-storage permission.

---

## v1.12.62 — 23 November 2026 — Centered where you can see; On route; the fire type before the alarm

Goes with backend v1.12.52.

- **Center and navigation put you where you can see** ("it centers the whole
  screen but the drawer blocks it"; answered "Visible center"). The map puts
  you in the middle of the part the drawer leaves in view, or low in it while
  navigating, and follows as the drawer moves. Where a drawer can cover most
  of the map, Center first brings it back down. On Track it live, LIVE, the
  Coordinator and Responder maps, directions and the residents' map.
- **The fire type comes first** ("before to proceed with positive fire
  alarm, someone should fill the fire type first"). Until the first fire team
  on scene says what is burning, the alarm sheet says so instead of offering
  levels.
- **On route** replaces "En route" in every text ("change the text en route
  to on route totally").

---

## v1.12.61 — 23 November 2026 — The percentage circle is back; the alarm level in its place

No backend change.

- **Getting you help keeps its percentage circle** ("don't remove that circle
  with percentage"; answered "A. Becomes title" and "Only if needed"). The
  alarm banner of v1.12.60 took the circle's room, on most phones from the
  moment a fire was acknowledged, and made short ones scroll. While there is
  an alarm it is now the title, and the steps tighten only where they must:
  the finished ones fold to a line, then all five share a card. The circle
  never leaves. The page doesn't scroll at the standard type size; at a large
  one on the shortest phones it scrolls rather than lose the circle.
- **Track it live** ("put the alarm level between incident lifecycle and who
  acknowledge it"; answered "Small badge" and "Only this one"): status, fire
  type, the stages, the alarm, who acknowledged. Pulled down, the sheet shows
  the alarm as a badge in the time's place. Every other detail screen keeps
  the banner at the top.
- The circle's stage reads in Tagalog, and shows from a 100 dp circle up.
- **Want to be an affiliate? Register here** opens the Admin console's form at
  its own address, not through the retired one's redirect.
- **No microphone or storage permission** (answered "Remove them"): the
  camera plugin declared both, and RepLiT uses neither.

---

## v1.12.60 — 22 November 2026 — The alarm status, highlighted, for everyone; Alarm Escalations

Goes with backend v1.12.49.

- **The alarm status on every detail screen** ("fire alarm status can be seen
  in any details info. because it is essential to be seen by anyone. and
  highlight it in the details because it is crucial"; answered "Everyone,
  everywhere"; `lib/widgets/alarm_status_banner.dart`): a banner with the
  level, or Under control or Fire out, in color, icon and words, and a badge on
  lists and map cards. A raised alarm is solid red. Staff read who set it;
  residents read what it means, never a name.
- **Under control:** a Fire Volunteer or BFP coordinator's FC-2 warns that
  everyone will see it, and the banner has Withdraw for them.
- **A raised alarm opens the fire** when its notification is tapped.
- **Requests are Alarm Escalations** on BFP's screen, the Profile and queue
  rows, the sheet and the notification, in English and Tagalog.

---

## v1.12.59 — 22 November 2026 — Drawers slide down and close; a warning before every fire code; responders' codes

Goes with backend v1.12.48.

- **Every drawer slides down** ("fire code drawer slider can be slide down
  like alarm level to get back to incident detail but it isn't"; answered
  "All drawers + X"). A long drawer filled the screen: its list took the
  swipe and its handle was under the status bar, where a swipe pulls the
  phone's notifications. Drawers now stop below the status bar at 90% of the
  screen, follow a pull down from the top of their list or from anywhere on
  their header, and have a Close (48 px) unless they must be answered
  (`lib/widgets/sheet_grip.dart`, `showAppSheet`). The truck list, map
  details, About, phone and email code drawers now use the same body.
- **A warning before every fire code** ("when the firecode is pressed please
  make a warning interface first because what if it's mistouched?"; answered
  "Confirm sheet"; `lib/widgets/code_confirm_sheet.dart`): the code, the fire
  and who is alerted, then Cancel or Send. Send arms after half a second, so a
  double tap cannot send. Nothing is sent by a swipe or a tap outside.
- **Responders have the Fire codes drawer** (answered "Same drawer"; missed in
  v1.12.58, where a press was to show everywhere): everything pressed, by whom
  and when, and the codes they may press (`lib/models/fire_code_rules.dart`,
  as the server's rule). The shortcuts stay, and ask first.

---

## v1.12.58 — 20 November 2026 — Fire codes heard; a ripple on every fire; Report in the bar

Goes with backend v1.12.46.

- **A fire code is shown and heard** (20 Nov: "if they press the fire code,
  there's nothing happening"; answered "Show it and alert", "By what the code
  asks"). LIVE's Fire codes row shows the latest press ("FC-6 · Water Supply
  Needed · 3 min ago · Ana Cruz"), and the codes sheet lists what was pressed
  on that incident. An alert for a code opens its incident.
- **Every fire ripples out to 100 m** ("make the incident in the map has a
  pulsing location marker through the whole 100m area"): a ring grows from
  the fire to 100 m and fades, every 2 seconds, on the residents',
  coordinators' and responders' maps, LIVE, Track it live and the route to a
  fire (`lib/widgets/fire_ripple.dart`). Not drawn when the phone removes
  animations.
- **Hydrants are gray until checked** ("make all of the fire hydrants as
  unverified and make it color gray"): a hydrant nobody checked on the ground
  in the last 6 months is gray on every map; one checked is blue. Its sheet
  says Verified or Not verified.
- **Report in the staff bars** ("make it queue, map, report, and profile"):
  the coordinator's bar is Queue, Map, LIVE, Report, Profile; the
  responder's Duty, Map, RUN, Report, Profile, with Alerts as the bell on
  Duty. Report opens the camera, as the header button did.
- **No "Watching Pasay" pill** ("it is redundant"): the residents' map shows
  the pill only without signal ("No signal", "Queued").
- **Update notes say what's new** ("remove the 'merge pull request...'"): the
  release workflow writes the notes from the release pull request's "What's
  new" list (`.github/scripts/release_notes.py`), and the update sheet leaves
  out any merge message or title line.

---

## v1.12.57 — 20 November 2026 — Every fire in its barangay; the barangay layer

Goes with backend v1.12.45.

- **A fire says its barangay** (19 Nov: "Concha Street corner Camba Street,
  Barangay 70 Zone 10, Tondo, Manila ... we are covering metro manila for
  now"). Alerts and lists show the server's short name ("Near F. Victor St.,
  Brgy 76, Pasay"); the incident's detail screens, for residents,
  coordinators and responders, show the full place under its title ("Near F.
  Victor Street, Barangay 76 Zone 10, Pasay"), else the phone's own street
  lookup as before. Tagalog says "Malapit sa ...".
- **The barangay layer on every map** (19 Nov: "displayed as a clean layer
  so you can color-code and highlight fire risk zones"). Two chips, on the
  resident map and the coordinator's and responder's maps:
  - **High fire risk**, on at first: Pasay's eight High fire-risk zones (86
    barangays) filled red. A tap on one says "Barangay 51 Zone 8, Pasay ·
    High fire-risk zone (research-based)": never a BFP designation.
  - **Barangays**: every barangay's border in Metro Manila, dashed, from
    street level in (`lib/widgets/barangay_layer.dart`).
  The admin-drawn Risk zones stay their own chip. The layer is kept on the
  phone with the others for maps without signal.

---

## v1.12.56 — 20 November 2026 — Your own report, codes in LIVE, shelters by car

Goes with backend v1.12.44.

- **A staff report opens the incident you work** (19 Nov: "there's an
  unexpected error when the coordinator report a fire incident himself and
  he acknowledge it by himself too"; answered "Acknowledged on sending"). A
  coordinator's or responder's report starts acknowledged by their
  organization, so it opens as their incident, ready for I am going, not as
  a resident's tracker. The error was the server's: see backend v1.12.44.
- **Fire codes are in LIVE's incident drawer** (19 Nov: "fire code logical
  flaw. put it in the incident details drawer. the coordinator cannot change
  screen because of that thing"). A Fire codes row under Alarm level opens
  that incident's codes; the Codes tab is gone, so the bar is Queue, Map,
  LIVE and Profile, with LIVE still in the middle.
- **Shelters can be tapped on staff maps** (19 Nov: "in citizen, the hydrants
  and evacuation sites can be touched. but in coordinator and responder
  cannot"). A shelter opens its details with Directions by car, as water
  sources do since 1.12.55. Residents get Directions on foot to a shelter
  ("shelters for citizens only walking by default").
- **Track it live shows one shelter** (19 Nov: "the evacuation centers
  bombarded the map so that the citizen cannot see where the firefighters
  are"): the nearest open one to where the resident is now, else to the
  fire, and it changes as they move.

---

## v1.12.55 — 20 November 2026 — Water sources from the staff map

Goes with backend v1.12.43.

- **Tap a water source on a staff map** (19 Nov: "From the map"). On the
  coordinator's Map tab and the responder's field map, a hydrant, body of
  water or cistern opens its sheet: what it is, its status ("Low pressure")
  and who last checked it ("Checked 2 hours ago by BFP Pasay"). A row under
  "Around you" opens the same sheet (`lib/widgets/water_source_sheet.dart`).
- **Directions, by car, for every staff member** (19 Nov: "shelters and
  hydrants for staffs (4 wheeled car)"). Directions has a third kind,
  `DirectionsTo.place`: a drive like the fire's, with the routes to choose
  from first, as a shelter's.
- **A hydrant's status from the field.** Fire Volunteer and BFP coordinators
  and responders choose Working, Low pressure, Broken, No access or Under
  maintenance, with an optional note. It is on every map at once.
- **Coordinators propose, an Admin approves.** A Fire Volunteer or BFP
  coordinator edits a source's details or switches it off, saying why. Their
  + on the map adds one at a pin: a hydrant, a body of water (named) or a
  cistern. Each goes to an Admin, who approves or rejects it in the console's
  Water resources, and the coordinator is told the answer in Alerts.
- **Residents see where water is, never its status.** The resident map's
  hydrant and cistern details no longer show a status.

---

## v1.12.54 — 20 November 2026 — The far-fire alert in the team's own voice

App only; the backend stays at v1.12.42.

- **"Fire verified" plays the team's own recordings** (19 Nov: "I have these
  mp3 file for the english and tagalog sound of far notification"). They
  replace 1.12.53's placeholders under the same names, in `res/raw/` and
  `assets/sounds/`: `sound_far_en.mp3` (English) and `sound_far_tl.mp3`
  (Tagalog). The channels name their files, so a phone that updates plays
  the new recordings on the same channels; no channel changed. A fire within
  100 m still asks "Do you see it too?" in the citizen recording.

---

## v1.12.53 — 19 November 2026 — A fire is called by its street; a far fire has its own voice

Goes with backend v1.12.42.

- **A fire is called by its street, never "Area 3"** (18 Nov: "instead of
  area, it will be called 'Near [street]' or the street itself because 'Area
  #1' is not appropriate or overwhelming to citizens and to all"; answered
  "Corner, else Near", and the number "Nowhere on screen"). The server names
  each fire after the streets around it: "Taft Avenue corner Gil Puyat
  Avenue" where two streets meet, else "Near F. Victor Street", with "(2)"
  for a second live fire of the same name. Every screen shows that name, for
  residents and staff alike; in Tagalog, "Malapit sa F. Victor Street", and a
  corner reads the same in both (`lib/i18n/fire_names.dart`). The coordinator
  screens' own "Area 1.2" went with it, and "Area" as a word became
  "incident" or "fire" (the map layer is Incidents; "Route to the fire").
  Your report's step says "New incident: Near F. Victor Street" or "Matched
  to the fire near F. Victor Street".
- **A far fire has its own voice** (18 Nov: "create a placeholder for voice
  for far incidents (outside 100m). and remain the sound of near incident").
  "Fire verified", which every resident gets once responders verify a fire,
  plays a voice of its own in the reader's language
  (`res/raw/sound_far_en.mp3`, `sound_far_tl.mp3`, on two new channels,
  "Fires verified (English)" and "(Tagalog)"). They are placeholders, read by
  the LIT voice; the team's own recordings replace them under the same file
  names, in `res/raw/` and `assets/sounds/` alike. A fire within 100 m still
  asks "Do you see it too?" in the citizen recording.

---

## v1.12.52 — 19 November 2026 — Prank reports pause reporting, step by step

Goes with backend v1.12.41. Comes before the street names, planned as 1.12.51 and shipped as 1.12.53.

- **Reporting paused after a prank report** (19 Nov: "a false alarm or prank
  report can be temporarily cannot report and has a progressive penalty").
  When staff find a report was a prank (never an honest mistake), its
  reporter's reporting pauses: 24 hours, then 7 days, then 30 days, then no
  reporting until an appeal is granted, counted over 12 months. The new
  Reporting paused screen (`ReportingPausedScreen`) says until when and why,
  keeps "Emergency now? Call 911" at the top with "You still get fire
  alerts", explains how strikes work, and takes an appeal (500 characters, no
  emoji) that someone other than whoever gave the strike decides.
- **The SOS button stays instant.** The phone keeps the last answer
  (`ReportingStanding`, refreshed when the home screen opens), so the camera
  opens at once unless reporting is already known to be paused; then Reporting
  paused opens instead (`openReportCamera`: the SOS hold, "Do you see it
  too?", and adding a report to a fire). A paused report the server refuses
  (`reporting_paused`) opens the same screen, and the offline queue drops it
  with the refusal in the app's words.
- **What a false alarm costs**, once per strike: the truck sent to the wrong
  place, the neighbours alarmed, the Fire Code (RA 9514 §8(i), fines up to
  ₱50,000) and the growing pause. "I understand" records it.
- A strike's alert, its second check and an appeal's answer open Reporting
  (`report_strike`).
- **Coordinators: Reject as a prank.** On the Reject sheet, "Prank or misuse"
  now asks what showed it was a prank (the resident reads it) and whether it
  was a serious case (a truck went out, a real household targeted: at least
  the 3rd strike), and says the first resident who reported it gets a strike,
  neighbours are not affected and 911 is never blocked. Every other reason is
  an honest mistake and gives none.

---

## v1.12.50 — 18 November 2026 — No emoji in any text box; all of Metro Manila on the map

Goes with backend v1.12.39. These were pushed to v1.12.49's branch after it
was merged and released, so they come as their own release.

- **All of Metro Manila on the map, from street level in** (18 Nov: "now,
  let's get all of the data within metropolitan manila only"; "Only nearby,
  when zoomed in"). The map layers now hold about 3,100 places across Metro
  Manila: hydrants, covered courts as shelters, cisterns and bodies of water.
  On every map (the resident's, the coordinator's, the responder's field map,
  and the BFP and sub-admin dashboards), a layer's places are drawn from zoom
  14 in, and only those on screen; further out, "Zoom in to see the places
  you turned on". All of them are still downloaded and kept for offline use.
  Incidents, a risk zone's area and "you are here" show at every zoom
  (`lib/widgets/map_layer_gate.dart`).
- **No emoji in any text box** (18 Nov: "make in any characters typing in
  every typebox in the app and web cannot be typed by any emoji"). All 26 text
  boxes take `NoEmojiFormatter` (`lib/widgets/no_emoji.dart`): emoji, skin
  tones, joiners, flags and keycaps are dropped as they are typed or pasted;
  everything else, ñ included, goes in as typed, and the cursor stays put.
  `test/no_emoji_test.dart` fails if a text box is ever added without it.

---

## v1.12.49 — 18 November 2026 — Confirm your email; every resident hears of a fire; BFP raises the alarm; the iPhone's icon

Goes with backend v1.12.38.

- **Confirm your email before using RepLiT** (18 Nov: "an illegitimate email
  can still signup ... because of the 'later' button"). Sign-up's email sheet
  has no Later and cannot be swiped away; "Wrong email? Start over" signs out,
  back on the form. A resident whose email is not confirmed sees only Confirm
  your email (`EmailGateScreen`): it notices a link opened anywhere, offers 911
  and Log out, and is shown at start-up or on any refused request
  (`EmailGate`). The server deletes an account never confirmed a day after
  sign-up.
- **A verified fire, for every resident**: the new "Fire verified" alert opens
  the fire's details, where only those within 100 m can add a report.
- **BFP raises the alarm itself**: on LIVE, a BFP Coordinator's alarm row
  opens "Raise the alarm?" (levels above now, an optional note), with the
  Fire Volunteer requests waiting a tap away (`raiseAlarm`).
- **The fire type for residents**: the fire's details and the reporter's live
  tracker show "Fire type: Structural — Residential · {team}" once the first
  fire team on scene says (`ResidentFireTypeRow`).
- **The Android icon is the iPhone's** (18 Nov: "make the logo of android same
  as iphone"): a flat #171717 ground and the iPhone's flame and pin, sized and
  placed as on an iPhone, made from its 1024 px icon for every density; a
  one-colour version for themed icons; the older Androids' square and round
  icons cut from it.
- "Emergency now? Call 911" on the phone and email steps is in Tagalog too.

---

## v1.12.48 — 17 November 2026 — Updates download in the background

App only; the backend stays at v1.12.37.

- **Check for updates hands the download to Android** (17 Nov: "add the
  background downloading when updating, because it can be interrupted").
  Android's DownloadManager downloads the new APK, so leaving RepLiT, locking
  the phone or even closing the app no longer stops it. Its progress shows in
  the notification shade, and it picks up again after a lost connection (the
  sheet says "Waiting for a connection…"). When it is done, "The update is
  downloaded" comes up, in English or Tagalog, on the "New Update!" channel;
  its tap opens Check for updates, which opens Android's installer. The
  SHA-256 check before installing is unchanged.
- Opening the sheet again while Android is downloading follows that download
  (its progress, no second download). An older release's download, or one
  that failed, is dropped. The installer opens only with RepLiT in front, as
  Android requires.
- On a phone where DownloadManager is off, the app downloads the update
  itself, as before.
- The update now waits in the app's own files on external storage
  (`files/updates`), where DownloadManager can write; an APK left in the
  cache by an earlier version is cleared (`UpdateDownloads.kt`,
  `res/xml/update_paths.xml`).

---

## v1.12.47 — 17 November 2026 — No ferries; Log out asks first

Goes with backend v1.12.37 (the console).

- **Directions never cross by ferry** (17 Nov: "the map uses ferry boat, what
  happened"). Mapbox and OSRM both route over a ferry when it is shorter, and
  nothing told them not to. A ferry keeps a timetable, and no fire truck or
  person leaving a fire waits for one. Driving now asks Mapbox to leave ferries
  out (`exclude=ferry`). OSRM's public server refuses that flag ("Exclude flag
  combination is not supported"), and Mapbox's walking does not take it, so
  every route with a ferry step is also dropped from the answer. When only a
  ferry would do, there is no route rather than a crossing by boat
  (`lib/navigation/routing_service.dart`).
- **Log out asks first** (17 Nov: "if the user press logout it make it having
  a confirmation"): "Log out?", saying the phone gets no fire alerts until you
  sign in again. On a resident's Profile, a responder's and a coordinator's,
  the staff menu, and the phone-number step. Being signed out by the app
  (another phone, a frozen account) does not ask (`lib/widgets/confirm_log_out.dart`).
- The phone-number step's sign-out button said "Sign out" in English even in
  Tagalog; it is now "Log out", like everywhere else, and translated.

---

## v1.12.46 — 16 November 2026 — The smallest phones

Goes with backend v1.12.36. The fit tests started at 360 wide; a new one
(`test/small_phone_fit_test.dart`) pumps 28 screens, residents' and staff, at
320 x 568 and 375 x 667, at normal text and at 1.3x, with the server down. It
found four places where something ran off the screen, now fixed:

- **"Opened on another phone"**: Exit was 48 px below a 320 x 568 screen (314 px
  at 1.3x). The message now scrolls when it must, and Exit stays on screen.
- **Every "unavailable" / empty state** (the shared `EmptyState`) scrolls when
  its space is too short, so "Try again" is reachable: BFP's alarm requests ran
  29 px off (127 px at 1.3x).
- **Notifications**' title and the **Nearby fire alert** chip wrap instead of
  running 40 px and 16 px off the right edge at 1.3x.
- **Five wrong passwords and the account waits** (backend v1.12.36). Sign in,
  Change password and Delete my account now say how many minutes to wait, in
  English or Tagalog, and point to Forgot password? (`lib/api/sign_in_limits.dart`).
  When too many people sign in at once, they say to wait a few minutes instead
  of showing a server error.

---

## v1.12.45 — 16 November 2026 — 30 days to change your mind; a residents' site

Works with backend v1.12.35. No new permission.

- **Delete my account freezes the account for 30 days first.** The screen says
  what happens right away (signed out on every phone, no alerts), for the 30
  days (kept, frozen) and after them (deleted for good; reports stay without
  your name). Sign in then says the day it goes.
- **Restore my account**: signing in to a frozen account offers it, then signs
  in as usual. A phone still signed in when the account is frozen elsewhere is
  signed out, with the day it goes.
- **The privacy policy and the account page** are on the residents' site,
  reportwhatslit-app.vercel.app, not the Admin console's address.

## v1.12.44 — 16 November 2026 — The QA run's fixes; ready for Google Play

Works with backend v1.12.34 (account deletion, and the name and email checks).
With an older backend everything works but Delete my account. No new
permission; Google Play's copy has one fewer (it cannot install apps).

### From the QA run on the Realme C75 (15–16 Nov)
- **Signing in with no internet** (C-04) said the server's address and "install
  the latest version", in English only. Now: "No internet connection. Turn on
  mobile data or Wi-Fi, then try again. Hotlines work without internet.", in
  English or Tagalog. Create account no longer shows a developer's message.
- **The map offline** (G-12) says so in words: "You're offline. The map shows
  what was saved…; reports wait and send themselves once there is signal."
- **Your reports** (H-16) show each report's photo; tap it to see it whole.
- **Names** (Z-10) are letters, with spaces, periods, apostrophes and hyphens:
  no digits, no emoji, on Create account and Edit profile (the server checks
  too).
- **Email addresses** (D-02) must be whole, and the server refuses one whose
  domain takes no mail ("No email can reach this address…").
- **Tagalog** (Y-01): the last English words on Sign in, the map ("Offline")
  and Your reports ("fire out").

### Google Play
- **Delete my account** (Profile, at the bottom): what goes and what stays,
  your password, then the account is deleted and the phone signed out. The same
  on the web: reportwhatslit.vercel.app/delete-account.
- **Privacy policy**: Profile → Privacy policy, and on Create account.
- **Google Play's own copy** (docs/play-release.md): an app bundle signed with
  the upload key, built by every release once the key is in the secrets. It has
  no updater ("Check for updates" opens the Play Store page), is never sent the
  GitHub "New Update!", and lets people past the Developer options warning
  (Continue anyway). The APK page's copy is unchanged.

---

## v1.12.43 — 13 November 2026 — The map where you are; the ID in one camera; tablets

Works with backend v1.12.33 as it is. No new permission.

### The map opens where you are
"the map still locates pasay, what if the map stays still where the user is
or was. and it has "LOCATING YOU""; answered: where you last were.

- **Leaving the map and coming back** (to the hotlines and back, say) opened
  it on Pasay City, then jumped to the resident a moment later. Now it opens
  on the last spot this phone knew, at street level.
- **That spot is kept on the phone** (`LastPlace`), so a restart opens there
  too. Only a phone that has never had a fix starts on Pasay.
- **The map moves only if the resident has moved.** A fresh fix within 30 m
  of where it opened leaves it still.
- **The location card says LOCATING YOU** until the fresh fix answers, then
  the street. A fix on the same spot (within 75 m of where the last street
  was found) shows that street at once, before the phone's geocoder answers.
- **Skeletons while the map loads** ("create a skeleton loading on that map
  screen"; answered: on the map; every other screen keeps the splash's
  loader):
  - the card's second line and the "Active areas near you" rows show their
    shape, with a light passing over them, until the fix and the areas
    answer;
  - with reduced motion the light holds still.

### The National ID in one camera
"the step by step is not seamless, it goes to "check your photos" screen very
fast"; answered: one camera, three steps.

- **Why it flashed.** Each photo had a camera screen of its own. Between two
  photos one closed, the ID screen showed for a moment, and the next opened.
- **Now the photos still to take are taken in one camera screen.**
  - After each photo, its tick shows for a moment, then the guide becomes the
    next one's.
  - The ID's front and back share the back camera, which never closes
    between them. The front is now taken at the back's higher resolution.
  - For the face, the back camera is closed in full before the selfie camera
    opens, so two cameras are never open at once (the cause of the 1.12.40
    freeze).
  - "Check your photos" comes once, after the last photo.
- **Closing the camera part-way keeps what was taken:** the next go starts at
  the photo still missing. Retake still opens just that one photo.

### Tablets
"the responsiveness for tablets ... we want to make it responsive to all
devices"; answered: maps full, the rest centred.

- **Before,** the whole app was one 600 px column with dark sides, the map
  included.
- **Now each screen has its own frame.**
  - Maps and cameras fill the tablet: the citizen map, the coordinator's map
    and LIVE, the responder's field map, directions, live updates, area
    detail, the neighbour alert, the dashboards, the SOS and ID cameras.
  - Reading screens keep the column, centred on the ground.
  - On the tab screens (Hotlines, SOS, Guides, Profile, and the staff apps'
    reading tabs), the ground and the bottom bar run edge to edge while the
    content keeps the column. The bar's tabs stay the column's width,
    centred under the disc.
- **On a full-width map,** the "Active areas near you" sheet keeps the
  column's width, centred.
- **The ID card's guide** stays a card's size (at most 520 px wide) on a
  tablet's full width.
- **Phones are unchanged.**

### Tests
- `test/map_screen_test.dart`:
  - The map opens on the last spot at street level, with LOCATING YOU and
    two skeletons until the GPS answers.
  - The last street names a fix on the same spot at once.
  - A phone that never had a fix starts on Pasay.
  - The fix is kept for next time.
  - On a tablet the map is full width and its sheet keeps the column.
- `test/id_camera_handoff_test.dart`:
  - One camera screen for the three photos: no close between front and
    back; the back camera closed before the face's opens; "Check your
    photos" after.
  - Closed after the front, that photo is kept and the next go opens on the
    back.
- `test/responsive_test.dart`:
  - Every pushed page has its own column; the ground is painted beside it.
  - A full-bleed screen fills the tablet.
  - A tab's bar runs edge to edge over its column.
  - A screen that stops filling the tablet goes back to its column within
    the same frame.
- `test/coordinator_experience_test.dart`: the report-filed test runs at a
  phone's size. On the default 800 px test window the page now keeps the
  tablet column.

---

## v1.12.42 — 13 November 2026 — Every sound anew; screens open at once; admins on the web

Goes with backend v1.12.33. They can deploy in either order: until a phone
registers with 1.12.42, the server tells it on the channels it had. No new
permission.

### Sounds
"check all of the sounds and apply it to the new. because we found some
errors in sound"; the recordings in NOTIFICATION SOUNDS, by who hears them.

- **Every sound on a channel made anew.** A phone that had the app before
  v1.12.23 held its alert channels by resource number. Every recording added
  since then moved those numbers, so on such a phone a Medical alert played
  "fire out" and a Police alert played the Medical sound. This version
  deletes every sound channel the app ever made and makes each one anew,
  naming its file. Every recording in the app is now byte for byte the one
  in NOTIFICATION SOUNDS.
- **The verified step has its new recording**, "02 REPORT ACKNOWLEDGED", on
  the "Report acknowledged" channel.
- **The National ID's result has its own sounds**: ID VERIFIED, and ID NOT
  VERIFIED when you are asked to try again.
- **A fire near a resident plays "01 NEARBY INCIDENT"**, the first alert as
  well as its reminders; the first used to play the staff fire alarm.
- **No phone tone anywhere.** Every notification plays a recording. One
  meant for a channel this phone does not have plays the residents'
  recording, under "Other notifications".
- In the phone's notification settings, RepLiT's channels appear afresh.
  A channel someone had silenced needs silencing again.

### Screens open with what they last showed
"it is verified but after I've pressing the home and going back to profile
it is still fetching ... do it to all screens as possible".

- **Each tab used to open empty and fill in a moment later.** Every tab is
  made anew on each visit, so Profile showed a name taken from the email,
  "0% verified" and "Add your National ID" until the server answered.
- **Now each screen starts from its last answers and refreshes behind
  them:** Profile, Verification, Alerts, the map's incidents and evacuation
  sites, My reports, and a report's status.
- **Profile never guesses.** Before your verification has ever loaded, it
  shows your account's own percentage and no next step.
- **Profile asks again on its own** when "National ID verified" (or "not
  verified") arrives, and when you come back to the app.
- **Answers belong to the account signed in.**
  - Who you are, your verification and your alerts are also kept on the
    phone, so they show from the first screen after the app starts.
  - The rest is kept only while the app runs.
  - Signing out forgets all of it.
- The monorepo has no part in this: it is a copy of the code, and nothing
  is built or served from it.

### Admin accounts sign in on the web
"all admin accounts should be logged in web only, not on mobile".

- The app opened coordinators and responders in their own apps and took any
  other account for a resident. So an Admin (`barangay76.admin`,
  `bfp.admin`, `pnp.admin`, and the rest) landed in the residents' app.
- **Now signing in with an Admin account is refused.** It says "Admin
  accounts sign in on the web console, not in the app:
  reportwhatslit.vercel.app". Nothing is kept, and the phone is not
  registered for the account's pushes.
- **An Admin already signed in on a phone** is signed out when the app
  opens, and told the same.
- **Signing out never holds the message.** Each server step gets at most 5
  seconds (`WebOnly.cleanupFor`): dropping the phone's push registration,
  then revoking the session. The session on the phone is forgotten either
  way.

### Barangay 76's teams
Done in the data with backend v1.12.33; no app change is needed.

- Six new accounts belong to Barangay 76 itself:
  - `barangay76fire.coordinator1`, `.coordinator2` and `.responder1`: Fire
    Volunteer.
  - `barangay76medic.coordinator1`, `.coordinator2` and `.responder1`:
    Medical.
- They work in the coordinator and responder apps like any other team.
- `barangay76.responder` is now `barangay76.responder1`.

### Tests
- `test/v1_12_42_test.dart`:
  - The cache: one account's answers are not another's; they are on the
    phone for the next start and forgotten at sign out; it is opened by the
    token's account; the client keeps each answer.
  - Profile at once by name and percentage, never the email and 0%; its own
    percentage before the verification answers; asking again when told.
  - Alerts listed at once.
  - An Admin refused at sign in with nothing kept; a resident signs in as
    before; signing out goes ahead when nothing answers.
  - The admin tests stand WorkManager aside (`LocationBeacon`'s test
    scheduler). The first 1.12.42 build failed on the release workflow's
    Linux machine: there WorkManager's plugin cancels a task by running
    `systemctl`, which never finishes under the test clock.
  - The channels made are exactly the ones the server names, each with its
    file; the old ones are retired; the fallback channel plays the
    residents' recording.
  - The National ID's two recordings.
  - The open app plays what each push would.
- Updated:
  - `test/sound_files_test.dart`: res/raw's list, and every file kept from
    the shrinker.
  - `test/new_update_test.dart`: the update channels are made by the shared
    helper, and the phone's-tone one is retired.
  - `test/v1_12_35_test.dart`: a neighbour's alert sound.

---

## v1.12.41 — 13 November 2026 — "New Update!" as soon as a version is out

Goes with backend v1.12.32: merge and deploy that first, so this release's
own "New Update!" goes at once. With an older backend the release still goes
out, and the push comes at that backend's next check. No new permission.

### Fixed
- **"New Update!" came too late to be seen** ("the "new update" push
  notification doesn't work on my android phone"). The backend told phones
  of a new version at its next check, 10 minutes apart, and by then the
  phone had updated from the banner: 1.12.40 came out at 12:16, the phone
  had it by 12:18, and the 12:26 check found it up to date, so it was never
  told. Now the release asks the backend to check as soon as it is
  published (`.github/workflows/android-release.yml`), and the backend also
  checks every 2 minutes by itself. A phone on an older version hears "New
  Update!" within seconds, with its own recording in the account's language
  (English or Tagalog, since 1.12.38), vibrating; tapping it opens Check for
  updates.

### Tests
- `test/release_workflow_test.dart`: the release asks the backend once it is
  published, asks again until the backend names that version, never fails
  the release, and sends the backend nothing.

---

## v1.12.40 — 13 November 2026 — The National ID camera, step to step; Lit's ring pulses

Works with backend v1.12.31 as it is. No new permission.

### Fixed
- **The National ID check's camera froze or went black after the ID
  front** ("the camera stucks after the front id capturing", on Android and
  iPhone). Each step's camera opened while the last step's was still
  closing, and that closing took the new camera's view with it: Android's
  camera plugin closes every preview there is, and an iPhone's two sessions
  on one camera clash. Now each step lets go of its camera before the next
  one opens, the photo just taken stays on screen while it slides away, and
  closing the camera (✕ or Back) lets go of it at once.
- The SOS camera does the same, so a quick Retake from "What are we
  sending?" cannot freeze either.

### The LIT tutorial
- **Lit's words sit centred beside him** ("it's inconsistent (has a blank
  space)"; answered: centred beside Lit). A short caption sat at his feet,
  a blank space under "STEP N OF 8" above it; a long one at the top.
- **The ring pulses where you must touch** ("make the guide line or guide
  shape blinking so the user knows and notice where to touch"; answered: a
  pulse, on those steps only): on tapping SOS, holding it, the shutter,
  Medical and Submit Practice Report, the coral ring brightens and a copy of
  it grows out and fades, about once a second. On the steps that are read
  (the location, the details, the updates) it stays still, so moving means
  "touch here". With reduced motion it stays still, drawn thicker.

### Tests
- `test/id_camera_handoff_test.dart`: the three steps with a stand-in camera
  that takes a moment to close, as a real one does: never two cameras open
  at once, each step's view live, none left on after; closing lets go at
  once. It fails on the old behaviour (the back's camera opened before the
  front's had closed).
- `test/lit_tutorial_test.dart`: Lit's words in his middle, short or long;
  the ring moving on a touch step, still on a read one and with reduced
  motion.

---

## v1.12.39 — 13 November 2026 — Lit speaks every step; the tutorial on a tablet

Works with backend v1.12.30 as it is. Adds Lit's ten new clips (about
1.4 MB). No new permission.

### Changes

**The LIT tutorial**
- **Lit speaks every step**: the recordings of 13 November for tapping
  SOS, holding it, the photo, checking the location and the report's
  receipt, in English and Tagalog. No step is captioned only any more.
- **Step 6 waits for Lit** ("it appears faster so it looks like a bug ...
  lit needs to stop speaking first and pause for 1sec before you go to step
  7"): "Practice report received. Nothing was sent." is said to the end,
  then a second's pause, then step 7. With Lit's voice off, the words stay
  a moment instead.
- **On a tablet, the lit control is where it is drawn.** The app is a
  column in the middle of a tablet's screen, and Lit's ring, with the place
  a finger reaches through, sat one margin to the right of SOS, over Guides.
- Lit stops only when the app goes to the background, not for a dialog
  over it (the camera's permission, asked as the photo step begins).

### Tests
- `test/lit_tutorial_test.dart`: every step's clip and the receipt's, each
  its own recording; step 6 timed with Lit talking and with his voice off;
  a tablet's column, where a tap on Guides waits and SOS is lit.

---

## v1.12.38 — 12 November 2026 — Lit's practice on the real screens, "New Update!" in its own voice

With backend v1.12.30 (the update push's recordings); against v1.12.29
everything works as before, and "New Update!" plays the phone's tone. Adds
the two update recordings and the practice photo (about 170 KB). No new
permission.

### Changes

**The LIT tutorial, on the real screens** ("the system or the real
reporting phase is in the tutorial (but it will not report officially)")
- Lit leads a practice report on the app's own screens, from the map: tap
  SOS in the bar, hold the real SOS button for two seconds, take a photo with
  the real camera, check the location the real GPS found, choose who
  responds, check the details, then Submit Practice Report. "Getting you
  help" then plays the stages a few seconds apart: waiting to be accepted,
  on the way, on scene, fire out.
- **Nothing is reported.** Send reads "Submit Practice Report" and sends
  nothing; no report, queue, history or timing is kept; the practice photo
  is deleted from the phone as soon as it is read, and the location never
  leaves it. On a phone whose camera will not start, the shutter takes a
  drawing instead.
- One control is lit at a time, and brought into view when its screen has
  scrolled it away; Lit's panel sits on the side with more room. The phone's
  Back is the tutorial's Back.
- **The language is chosen once**, on the first screen, for Lit and the
  whole app (the app's own English | Tagalog switch); the lessons have no
  switch.
- **Continue and Finish** are the full-width coral button under Lit, with
  Back as a link above it, the same on every lesson.
- **"Replay the tutorial" is on Profile** (More), and only there; not while
  a report is in progress. Offered once more to everyone, since it is new.

**"New Update!" in its own voice** ("update notification sound is in my
downloads (replit tutorial). so put it"; answered: by language)
- English accounts hear the English recording and Tagalog accounts the
  Tagalog one: on the push (new channels "App updates (English)" and "App
  updates (Tagalog)", still vibrating) and in the open app.

**Fixed**
- **"Retry camera" could not be pressed**: the camera's dark shade took
  every touch. At a large text size its message also sat under the location
  card; it now has the room the viewfinder had, and scrolls in it.

### Lit's lesson 02, to record
Lesson 02 is three steps on the real screens now; they are captioned without
a voice until recorded (03 stays as listed under v1.12.37):
- **Tap SOS** — "This is your home screen. When you need to report a fire,
  tap SOS at the bottom." / "Ito ang home screen mo. Kapag may sunog kang
  ire-report, i-tap ang SOS sa ibaba."
- **Hold SOS** — "This is the SOS screen. Press and hold the SOS button for
  two seconds. For practice, hold it now." / "Ito ang SOS screen. Pindutin
  nang matagal ang SOS button nang dalawang segundo. Para sa practice,
  pindutin ito nang matagal ngayon."
- **The photo** — "RepLiT asks for one photo of the scene. For practice,
  take a photo of anything around you. It is never sent." / "Isang litrato
  ng lugar ang hinihingi ng RepLiT. Para sa practice, kunan ng litrato ang
  kahit ano sa paligid mo. Hindi ito ipapadala."

### Tests
- `test/lit_tutorial_test.dart`: the whole practice on the real map, SOS,
  camera, form and "Getting you help", by its real gestures, with nothing
  reported or kept; the language chosen once; Back by the link and by the
  phone; Skip; a replay; mute; a failed clip; the background; a double tap;
  360 × 640 and 402 × 874 at large text sizes, never over what is lit.
- `test/sound_files_test.dart`, `test/new_update_test.dart`: the update's
  recordings in the app and for the phone, and their channels.

---

## v1.12.37 — 12 November 2026 — Lit's tutorial, National ID as designed, screens that fit

With backend v1.12.29 ("New Update!" and the fire-type rule); against
v1.12.28 everything works as before there. Bundles the Inter typeface and
the LIT tutorial's art and voice (about 5 MB). No new permission.

### Changes

**Reporting**
- **SOS is held for two seconds**, not three ("3-seconds are too long"), on
  the SOS screen and in the tutorial.
- **"What are we sending?", "Getting you help" and "Fire out" fit the screen
  without scrolling**, and the "Encrypted, shared only with responders" line
  is gone. Their spacing eases from a short phone to a tall one, and the
  progress ring and the photo take the room that is left; only a very small
  phone or a very large text size still scrolls, rather than cut anything
  off.

**The LIT tutorial** (in place of the old tour)
- Lit leads a practice report one action at a time, in the real report's
  order: hold SOS, take the photo, check the location, choose who responds,
  check the details, Submit Practice Report, follow the updates. One control
  is lit at a time and the lesson waits for it; Continue for the rest.
- English and Tagalog voice and captions, switchable mid-lesson; mute,
  replay, Back and Skip; Lit talks only while his voice plays.
- Nothing in it is real: no report, no upload, no alert, no GPS or camera.
- Offered once to each resident on the home screen (those who saw the old
  tour too), never over a report in progress; "Replay the tutorial" in Help.
- Lessons 02 and 03 are captioned without a voice until their clips are
  re-recorded (see below).

**National ID and verification** (as the Figma frames draw them)
- National ID is a guided flow: what it takes, then the camera for the ID's
  front, its back and your face in turn, Check your photos (retake any one
  alone), Send for review, and Sent for review with its steps.
- The camera's guides are the design's: the card's four corners, the face
  oval, and chips for the three photos.
- Verify your account lists its channels with their icons, "+N% · status"
  and Verified; a verified email shows masked.

**Staff**
- **Only the first fire team says what is burning.** Fire Volunteer or BFP,
  the first to answer; after that only that team corrects it, and the next
  teams, police, medical and barangay read it, with the team's name.
- **Lit's face** in the "Writing the CIAR" circle.

**The app**
- **"New Update!"**: when a new version is released, a push on a channel of
  its own ("App updates", the phone's tone for now, and vibration); tapping
  it opens Check for updates.
- **The version alone**, everywhere: Profile, Check for updates, the release
  and its files. Check for updates compares versions.
- **Inter**, the design's typeface, on every phone.
- No "tester" wording left.

### Lit's two clips to re-record
The supplied 02 says "Tap Report Incident" (a report starts by holding SOS)
and 03 says the location "may be different from where you are" (a report
carries the phone's own location). Their lessons show these captions until
new recordings replace them:
- **02** — "This is the SOS screen: tap SOS at the bottom of any screen to
  open it. When you need to report a fire, press and hold the SOS button for
  two seconds. For practice, hold it now." / "Ito ang SOS screen: i-tap ang
  SOS sa ibaba ng kahit anong screen para mabuksan ito. Kapag may sunog kang
  ire-report, pindutin nang matagal ang SOS button nang dalawang segundo.
  Para sa practice, pindutin ito nang matagal ngayon."
- **03** — "Check your location at the top. Your report carries where your
  phone is, found on its own, so responders can find you. Tap Continue." /
  "Tingnan ang lokasyon mo sa itaas. Dala ng report mo kung nasaan ang phone
  mo, na kusang nahanap, para mahanap ka ng mga responder. I-tap ang
  Continue."

### Tests
- `test/screen_fit_test.dart`: the three screens fit phones from 360 × 600
  to the 402 × 874 frame, measured in Inter.
- `test/lit_tutorial_test.dart`: every lesson's clip, caption and pose in
  both languages; the whole practice by its real gestures with nothing real
  changed; Back, Skip, Finish, replay, mute, a failed clip, the background,
  a double tap, small screens and large text, reduced motion; offered once
  per account.
- `test/national_id_test.dart`: the flow, the guides, the previews.
- `test/new_update_test.dart`, `test/v1_12_37_test.dart`: "New Update!",
  the fire-type rule, Lit in the CIAR card.

---

## v1.12.36 — 12 November 2026 — A suspended organisation is told why

With backend v1.12.28, where the central hub suspends, revokes or deletes an
affiliate organisation. No new permission or dependency.

### Changes
- **Someone of a suspended or revoked organisation is told why** where their
  account would have loaded (the splash, and after signing in): "Your
  organization's RepLiT access is suspended. Ask the central hub (Barangay 76)
  why…", or that it has been removed from RepLiT, in English and Tagalog,
  rather than "Could not load your account".

### Tests
- `test/v1_12_36_test.dart`: both refusals in the app's words, and nothing
  else taken for them.

---

## v1.12.35 — 12 November 2026 — Every alert vibrates, iPhones ring while open, one phone

With backend v1.12.27, which names the new channels and refuses an older
sign-in: deploy it after this release reaches phones. Adds the VIBRATE
permission (a normal one, granted at install; nothing is asked).

### Changes

**Alerts**
- **Every alert vibrates** ("vibration when notifying, both Android and iOS,
  every stage and every notif"). With the app closed: new vibrating copies of
  the report-stage channels, "Report updates" and "Updates" (a channel's
  settings are fixed once a phone has made it); the old ones stay for a
  server that still names them. With the app open: every push vibrates too,
  in the alert channels' rhythm on Android, and twice on an iPhone.
- **iPhones ring for news while the app is open** ("to make sound work on iOS
  when the app is open"). The iPhone build has no Apple push, so the open app
  reads the inbox every 15 seconds and, for anything new, plays the sound the
  push would have (the report's stage, the agency's alarm, the fire near
  you), vibrates, and shows the banner. News that is already old when the app
  opens stays in the Alerts list. Android keeps getting these from Firebase.
- **One phone per account: the newest sign-in wins** ("single device only
  policy ... a warning and a button will lead to exit"). Signed in on another
  phone, this one shows "Opened on another phone" over every screen, with
  EXIT: it forgets the session here (without signing the newer phone out)
  and closes the app; an iPhone goes to the sign-in screen.

### Tests
- `test/v1_12_35_test.dart`: the vibration call, which sound each kind of
  news plays, the watcher ringing only for new news and once, the refusal
  telling the app once per sign-in, and the warning's Exit.

---

## v1.12.34 — 12 November 2026 — What's burning, staff reports, System theme, one loader

With backend v1.12.27 (fire type, 50 m / 100 m, 18+): deploy it first. No new
permission or dependency.

### Changes

**Field**
- **"What's burning?" on arrival** (PRD v14 §4.5.3; Figma C18 / R08b). Once
  a unit is on scene and nobody has said, the picker opens by itself for the
  Coordinator or Responder who went; until it is answered a red row on LIVE
  and on the Responder's run asks for it. Six types, with the subtypes of
  Structural (no Agricultural), Electrical and Vehicular. Answered, the row
  names it ("Structural — Residential"), and a tap corrects it.
- **Coordinators and Responders report a fire** (PRD v14 §4.6.3; Figma C23 /
  R20): a **REPORT A FIRE** button on the Queue and Duty headers opens the
  same camera and report residents use. The report says "You report as …,
  counted as fully trusted", and after sending they stay in their own app.
- **The navigation panel gets out of the way**: while driving to a fire it
  folds down 3 seconds after it opens, or as soon as the vehicle moves; a
  swipe or a tap brings it back.

**Everyone**
- **50 m incident, 100 m corroboration**: every place that said 300 m (what
  joins an Area) now says 50 m, and every 150 m (who is asked "Is there a fire
  near you?") now says 100 m, in English and Tagalog; the Area circles and the
  maps that frame them follow.
- **Theme: System, Light or Dark** (Figma 14T, with System added). System
  follows the phone's light or dark and changes with it; it is the default.
  Whoever chose Light or Dark before keeps it.
- **One loading look**: every skeleton placeholder is gone. A screen that is
  loading shows the splash's mark and coral loader with what is loading; part
  of a screen shows the loader alone.
- **The light theme follows the Figma's light mode** (pass 7 variables):
  ground #F6F5F3, white cards, the 3 : 1 control border #8A847E, the deep
  brown accent #8C4F38, and the light danger, success, warning, police,
  medical, water and map colours.
- **18 and over**: the date of birth calendar ends 18 years back, and the
  server's refusal reads "You must be 18 or older to use RepLiT."
- **Back to the app after confirming an email**: the page the link opens has
  an Open RepLiT button (`reportwhatslit://`), which brings the app forward.

### Tests
- `test/v1_12_34_test.dart`: fire types to and from the server, the red row,
  the staff button, the Theme picker, the panel folding (3 s, moving, not
  asked), 18+. `test/loading_test.dart` replaces the skeleton tests;
  `test/theme_choice_test.dart` covers System. Older tests follow the new
  radii and the Theme row.

---

## v1.12.33 — 9 November 2026 — The En route sound, and a Rejected one

With backend v1.12.25, which names the new channels: deploy it first. No new
permission or dependency.

### Changes

**Sounds**
- **En route plays the En route recording** (9 November: "the phase is en
  route but the notification sound is on scene"). Since the stage recordings
  came in on 28 October, `sound_on_route.mp3` was a copy of
  `sound_on_scene.mp3`, for everyone who reported; a test let it through as a
  known copy. Both copies of it (res/raw, which a closed app's channel plays,
  and assets/sounds, which the open app plays) now hold the En route recording.
- **Rejected has its own recording**, where a rejected report played the
  general "Report updates" one: a new channel, "Report rejected"
  (`citizen_rejected_v1`).
- **"Incident verified" moved to a new channel** (`citizen_verified_v2`).
  `sound_rejected` sorts before `sound_verified`, so on a phone whose channels
  predate v1.12.23 (held by resource number) the old channel would have played
  the rejected recording. The old channel is deleted.

### Tests
- `test/sound_files_test.dart`: no two stages share a recording, with no
  exception any more; the five stages; res/raw's new list.

---

## v1.12.32 — 8 November 2026 — The sign-in screen fits without scrolling

App only. No new permission or dependency.

### Changes

**UI**
- **The sign-in screen fits the screen** (8 November: "why the sign-in
  screen is scrollable?"). A fixed 120 above the title made the page a
  little taller than a phone with a wider system font, and more so with the
  affiliate line, so it scrolled. Now the room above the title gives way
  first (up to 104, so the title still sits 120 down on the design frame),
  and the page scrolls only when it cannot fit at all: the keyboard up, a very
  large font, a small phone. A few gaps are tighter (32 under the subtitle, 18
  above SIGN IN, 12 above the hotline note). With Roboto it fits a 393 × 780
  screen up to a 1.2 font scale; a 360 × 700 one still scrolls a little.
- `FootedScroll.topRoom` lays the content and footer out for real rather
  than from intrinsic heights, which a text held narrower than the page (the
  subtitle, 306 wide) reports for the wrong width.

### Tests
- `test/login_fit_test.dart`: the room above the title gives way before the
  page scrolls; with room to spare the title sits 120 down and the footer at
  the foot; a very large font scrolls and nothing overflows.

---

## v1.12.31 — 8 November 2026 — The update banner on the home screen, one look for every Profile, affiliates from sign-in

App only; no backend change. No new permission or dependency.

### Changes

**Logic**
- **"There's a new update!" on the home screen** (8 November: "why there's no
  banner in the home screen?"). It was a pop-up for ten seconds, after a look
  at most every six hours that counted a look which found nothing: a release
  out an hour after a look went unseen for hours, and a pop-up shown as the
  home screen was drawn was easy to miss. Now the app looks every time it
  opens and on coming back to the front, at most every 15 minutes (the
  release's `latest.json`, a small file, not GitHub's rate-limited API), and
  the banner stays at the top of the home screen until UPDATE or ×: the
  resident's map, the coordinator's Queue, the responder's Duty
  (`lib/updates/update_banner.dart`). × keeps it away until a newer release.
- **An iPhone is told too.** Nothing sideloaded can update itself, so its
  banner says "RepLiT 1.12.31 is out. Install it with Sideloadly, as before.",
  with only ×. Its build numbers count apart from Android's (8 to 52), so it
  compares versions.

**UI**
- **The resident's Profile looks like the coordinator's and the responder's**
  (8 November): every row has its icon plate, the same one where staff have
  the row too (a key for Change password, an eye for Light mode), on the
  shared `ListRow`, under the same section headers.
- **"Want to be an affiliate? REGISTER HERE"** under "New to the app? CREATE
  ACCOUNT" on the sign-in screen opens the Admin console's affiliation form
  (replit-backend-5u9u.vercel.app/register) in the browser, or says where it
  is when no browser opens. In Tagalog too.

### Tests
- `test/update_nudge_test.dart`, rewritten: a look every time the app opens
  and at most every 15 minutes on coming back; a release out after a look
  that found nothing shows 15 minutes on; the banner stays; × until a newer
  one; an iPhone is told to use Sideloadly. The banner on the map, the Queue
  and Duty, not on the other tabs; an iPhone's check compares versions. The
  affiliate link and its fallback; every Profile row's icon.

---

## v1.12.30 — 7 November 2026 — Burner email addresses are refused

With backend v1.12.23, which refuses them; deploy it first. On an older
backend nothing changes. No new permission or dependency.

### Changes

**UI**
- **Temporary email addresses can't be used** (Disposable Email Address
  detection, 7 November). Signing up, a new responder's email and a staff
  Profile's personal email all say "Temporary email addresses can't be used.
  Use an email that will last, like your Gmail.", in English or Tagalog, and
  nothing is made or sent. The server decides what is a burner address; the
  app says it in its own words wherever the answer comes back (`ApiClient`).
- An account made with such an address earlier keeps working, but its email
  link says "Your email is from a temporary email service, so it can't be
  confirmed."

### Tests
- Sign-up, the email link sheet, New responder and the staff Profile each
  refuse a mailinator.com address in the app's words.

---

## v1.12.29 — 7 November 2026 — First and last name, and the email confirmed in Gmail

With backend v1.12.22: deploy it first. This app works with v1.12.21 too, but
then a confirmed email can be un-confirmed by asking again, and an old link
shows an error in JSON. No new permission or dependency.

### Changes

**UI**
- **First name and last name** at sign-up (7 November), in place of one Full
  name field. Both are required, with the email; the account's name is the
  two together.
- **The mobile number is optional** while SMS is unavailable: "Mobile number
  (optional)", with "Checking it by SMS is coming soon." under it. A number
  given has to be a PH mobile and is kept as a contact number, unchecked; no
  code is texted.

**Logic**
- **The email is confirmed in Gmail, in place of a texted code** ("instead of
  OTP, they will confirm it via email in Gmail"). The moment the account
  exists a link is emailed, and a sheet over the form says where it went.
  OPEN GMAIL opens Gmail, or the phone's email app for another address. The
  sheet sees the link opened by itself: on coming back from Gmail, or within
  five seconds if it was opened on a computer. Then EMAIL CONFIRMED, +10%,
  and Continue. Send again after a minute; Later goes on into the app, and
  Profile > Verify beside the email opens the same sheet.

**Android**
- `MainActivity`: `openMailApp` on the `replit/device` channel starts Gmail, or
  the phone's email app, at the inbox. An iPhone opens Gmail's address, then
  Mail's.

### Tests
- `test/email_link_sheet_test.dart` (17): sending as it opens or on Send the
  link, Gmail or another email app, Send again after a minute, confirmed on
  coming back or while open, Later, no connection, the wait and the day's
  links, a large font, Tagalog.
- `test/phone_signup_test.dart`: first and last name required, the optional
  mobile number, and sign-up ending in the email link sheet. 704 tests in all.

---

## v1.12.28 — 7 November 2026 — Email first, change password, Tagalog for staff, the two-state splash

With backend v1.12.21, which has to be deployed first (its migration
`20261106090000_staff_personal_email.sql` before it), and with
`REQUIRE_CITIZEN_PHONE_VERIFICATION=false` on Render: this app asks residents
for no mobile number. No new permission or dependency.

### Changes

**Logic**
- **"There's a new update!"** (WHAT'S NEXT, 1.1). On Android the app looks for
  a newer release by itself, once past the splash and when it comes back to
  the front, at most every six hours, and says so in a banner like an alert's.
  UPDATE opens Check for updates; closing it keeps it away until a release
  newer than that one. iPhones are sideloaded and look for nothing.
- **Change password** (1.2) on Profile for residents and staff: the current
  password, the new one twice. Other phones and browsers are signed out; this
  one stays signed in.
- **Email first** (2.2). Signing in and signing up take an email; the mobile
  number shows greyed out, "Coming soon", on sign in, on sign up and in
  Verification, and sign up texts no code. One switch turns it back on
  (`PhoneNumbers.open`, `lib/models/phone_numbers.dart`).
- **The app follows the account's language** (1.3): a choice made in the Admin
  console or on another phone reaches this one at start and at sign-in. A
  choice made here that the account does not have yet stands, and is sent at
  the next sign-in.
- **Staff accounts** (the 6 November list). Making a responder asks for their
  own email instead of a mobile number, beside the sign-in address now made
  agency first (`jdelacruz.firres@replit.com`); the link to set the password
  goes there, so there is nothing to hand over. A staff Profile whose sign-in
  is at @replit.com has a Personal email row, where password links go.

**UI**
- **The splash in two states** (2.1), as the Figma's 01 Splash: the
  flame-and-pin mark alone in the middle of the screen, then the coral loader
  and "Connecting to RepLiT" at the foot. No wordmark, glow or footer. The
  phone's own launch screen hands over to it without a seam: the same image at
  the same size and place on Android (12+ and 11 and older) and on the iPhone,
  Android 13+ on the app's own ground, the mark decoded before the first frame,
  and Android's slide-and-fade exit off.
- **Opening the app signed in shows no skeleton**: the splash stays until the
  account is loaded, and answers a slow or failed load itself. The skeleton
  remains only right after signing in, under the new mark.
- **Staff screens in Tagalog** (1.3): every line on the coordinator and
  responder screens and the older staff screens, 749 lines of B1 Tagalog.
  Language, Light mode and Change password are on the staff Profile.
- **Light mode for coordinators and responders**, and the older staff screens
  follow it instead of keeping dark colours.
- **"200 M FROM YOU"** on the nearby alert reads over the title in the accent
  ink, as the Figma has it, on both grounds; it was dark on dark in light mode.
- **"Are you safe?"** on the nearby alert comes in Tagalog too.

### Verified

- `flutter analyze`; `flutter test` (682 passed).
- On the Pixel 6 emulator (Android 15, a debug build): the launch screen and
  the splash measured frame by frame, the mark the same size and place to a
  pixel, no dim frame at the hand-off, the dark ground on a phone in light mode
  from the second launch on.
- Not run: a release build on a phone, an iPhone, Android 11 or older, a
  password change or a staff account against the live server.

---

## v1.12.27 — 6 November 2026 — Open the installer again, a smaller logo, "New to the app?"

With backend v1.12.20; nothing new needed from it. No new setting, permission
or dependency.

### Changes

**Logic**
- **"Open the installer again"** on the update sheet. Closing Android's install
  dialog, or tapping Cancel, no longer means a second download: a finished
  download waits in the app's cache while it is the newest release, so the next
  "Check for updates" offers **Install** at once, and it is cleared once that
  version is installed. Downloads go to a `.part` file, renamed when whole.

**UI**
- **The flame-and-pin mark a fifth smaller, and sized from the screen**: 80×112
  on RepLiT's splash on a 402-wide phone (64×90 at 320, at most 100×140 on a
  tablet), the wordmark and glow in proportion. Android 12+'s own launch
  screen shows it about a fifth smaller too (an inset of the launcher mark).
- **The iPhone's launch screen** had no logo: Flutter's 1×1 placeholder on
  white, a white flash in Dark Mode. It now shows the mark at a fifth of the
  screen's width (at most 100 pt), on #EEEDEA, or #131313 in Dark Mode.
- **Sign-in:** "New to the app? CREATE ACCOUNT" (Tagalog "Bago ka sa app?
  GUMAWA NG ACCOUNT") in place of "New to the barangay app?".
- **Tagalog tour:** "Laktawan" (Skip) stays on one line; Back and Skip share
  the bar's two sides equally, so the progress stays centred. The first tour
  screen scrolls instead of overflowing on a small phone at a large text size.

---

## v1.12.26 — 6 November 2026 — The app opens again, updates for anyone, the Figma splash

With backend v1.12.20; nothing new needed from it. New permission:
`REQUEST_INSTALL_PACKAGES`, for "Check for updates". The Firebase App
Distribution SDK is gone; testers still get every build through App
Distribution. **The APK is public** from this version: every build is also a
GitHub release (docs/ci-release.md).

### Changes

**Found**
- **1.12.24 and 1.12.25 closed on every Android phone a few seconds after
  opening.** The App Distribution SDK added in 1.12.24 (16.0.0-beta21) depends
  on `firebase-common` 23.0.0, which Gradle chose over the 22.1.0 in
  FlutterFire's BoM (34.15.0). 23.0.0 no longer has
  `FirebaseOptions.getRecaptchaSiteKey()`, which `firebase_core` 4.11.0 calls
  as Firebase starts, so the app died with a `NoSuchMethodError` on a
  background thread. It was not the Developer options check. Builds made
  without `google-services.json` never start Firebase, which is why no local
  build showed it.

**Logic**
- **The App Distribution SDK is removed**, which puts `firebase-common` back
  on 22.1.0.
- **"Check for updates" works for anyone (Android).** Every main build is also
  published as a GitHub release (`android-v<version>-<build>`) with a
  `latest.json` beside the APK: version, build, size, SHA-256, notes. The app
  reads the newest one's `latest.json` (a plain download, not GitHub's
  rate-limited API), downloads the APK with progress, and Android checks the
  SHA-256 before opening its installer, which asks once to allow installs
  from RepLiT. No tester invitation, no email to the team. iPhones still have
  no button.

**UI**
- **The splash** is built from the Figma archive's LOGO section: the
  flame-and-pin mark at 100×140 with its glow, the "REPLIT" wordmark made for
  each ground (black on light, white on dark) instead of a tinted copy, and
  "Connecting to RepLiT".

---

## v1.12.25 — 5 November 2026 — Developer options: a warning, like GCash

With backend v1.12.20; nothing new needed from it. No new setting, permission
or dependency.

### Changes

**Logic**
- **Developer options open to a warning, not a block screen.** With Developer
  options on, a release build on Android opens with the app dimmed under a
  warning, the way GCash does it: what was found, a reference code (Ref 02 for
  Developer options, Ref 03 when USB debugging is on too), **Exit**, which
  closes RepLiT and takes it out of Recents, and "In an emergency, call 911".
  The app can't be used until they are off. Switching them off in Settings
  and coming back clears the warning in place.
- **USB debugging on its own doesn't count.** It lives inside Developer
  options, and the Android emulator reports it on with Developer options off;
  counting it would leave nothing to switch off.

Checked with a release build on an Android 15 emulator: off opens to sign-in;
on shows the warning (Ref 03); Exit closes the app; switching them off while
away clears the warning on the way back, and on again brings it back.

---

## v1.12.24 — 5 November 2026 — The 5 November issue list, on the phone

With backend v1.12.20, which must be deployed first (its two migrations and
`PUT /auth/me/language`). New permission: `ACCESS_BACKGROUND_LOCATION`, asked
for only from Profile. New dependencies: `image`, `workmanager`, and Firebase
App Distribution (Gradle). The iPhone build (`ios-unsigned-ipa`) now comes from
`main`.

### Changes

**UI**
- **Tagalog mode** at CEFR B1 for residents: a Language switch in onboarding and
  on Profile, 811 lines translated, alerts in the same language. Staff screens
  stay in English.
- **Email and mobile hidden** on Profile until the eye is tapped.
- **The splash and top-bar logo** show on the light ground; the Android launcher
  icon is the flame-and-pin mark again; iOS shows "RepLiT".
- **"Responders" and "Pasay City"** instead of "Barangay 76".
- **Skeleton loaders** instead of spinners on loading screens.
- **National ID photos** come back as framed in the box, shown in its shape.
- **Drawer handles** stay put while the rows scroll.
- **"Check for updates"** on Profile (Android), through App Distribution.

**Logic**
- **Fire is locked in** on every report.
- **Developer options must be off** for a release build to run on Android.
- **The 150 m alert finds people where they are**: the phone reports its
  location every 5 minutes while open, and about every 15 while closed for
  residents who allow "All the time".

**Before it works on phones:** the Firebase App Testers API enabled for the
project, for "Check for updates".

---

## v1.12.23 — 2 November 2026 — Incident sounds, and "Active areas near you"

With backend v1.12.19, which needs nothing from this build and changes no push.
No new setting, no new permission.

### Changes

**Found**
- **On Scene announces "On route".** `sound_on_scene.mp3` is a byte-for-byte copy
  of `sound_on_route.mp3`: one ElevenLabs file (its C2PA id appears in both),
  added as both on 28 October, in assets/sounds and in res/raw. No On Scene
  recording exists in the repository's history or on the build PC.
- **Reported was not silent.** Sending a report played `report_sent.wav`, which
  the same commit had replaced with a 1.7 s recording in the stage clips' voice.
  The server sends the reporter nothing at that stage; the sound was the app's.
- **A channel can play another channel's recording.** Each channel stored its
  sound as a resource number, and adding the four stage recordings renumbered
  res/raw (`aapt2 dump resources`, v1.12.17 against v1.12.22): 0x7f0d0005 was
  `sound_medical` and is now `sound_fire_out`; 0x7f0d0006 was `sound_police` and
  is now `sound_medical`. On a phone that had the app before v1.12.20, Medical
  alerts play "Fire out" and Police alerts the medical recording. Seen on an
  Android 15 emulator: upgraded in place from v1.12.17, "alert_medical" still
  points at 0x7f0d0005 (not heard: the emulator ran without audio).
- **"Area 50.4" and "Area 50.3" were real, but not near.** They are the only two
  Areas still active (one report each, open since 29 October). With no GPS fix
  yet, `_nearbyAreas()` listed the newest two Areas in the city under "Active
  areas near you", and the map asked for the fix only after the server
  answered. So every resident saw those two on signing in until the GPS
  replied, and for good with location off. A server error read as "Nothing
  active".

**Changed**
- **Sending a report plays nothing.** `report_sent.wav`, `playReportSent()` and
  both switches for it are gone (Profile's "Notification sounds", Notification
  settings' "Report sent sound"). This replaces PRD v14 §4.13.4's "salamat!" cue.
- **Channels made from now on name their recording**
  (`android.resource://com.m2stz.replit/raw/sound_fire`), which renumbering cannot
  move. Channel ids are unchanged. Checked on the emulator: a fresh install
  names all ten; an upgraded phone gets the four stage channels by name and
  keeps its older ones by number.
- **The areas sheet names an Area only once it has measured it.** While the
  server or the GPS has not answered: "Checking what is happening around you…"
  over a placeholder row. With location off or refused, it says so and how to
  fix it; when the server fails, it says that. Otherwise it shows Areas within
  1.5 km, nearest first, or "Nothing active within 1.5 km". The map still draws
  every Area. The first fix gives up after 20 s, as the SOS screen does.

**Tests**
- `test/sound_files_test.dart`: every sound is the same file in assets/sounds and
  res/raw; res/raw keeps its list (a new file renumbers the channels); no two
  stages share a recording, except the On Scene copy above, named.
- `test/map_screen_test.dart`: six new cases for the sheet: GPS pending, server
  pending, nothing near, location off, location refused, server error.

**Still to do**
- **The On Scene recording.** Replace both copies of `sound_on_scene.mp3` with it
  under the same name, and delete the exception in `test/sound_files_test.dart`.
  Keep the name: renaming or adding a file renumbers res/raw.
- **Phones that had the app before v1.12.20** keep the swapped Medical and Police
  sounds until the app is uninstalled and installed again.

---

## v1.12.22 — 31 October 2026 — The National ID camera from Figma

App-only, UI. The backend stays at v1.12.18.

### Changes

- **The National ID photos open the Figma camera** ("20 National ID · ID photo",
  460:4632, and "20B · Selfie", 464:1209) instead of the phone's own camera app:
  close button, title, step, guide frame, hint, 76 px shutter and the camera-only
  note. Figma has no QR frame, so that step is frame 20 with a square guide, and
  the steps read 1 to 3.
- The viewfinder is darkened around the guide, so the words stay readable over a
  live scene. The flash stays off, and the cached file is deleted after capture.
- The QR photo is taken at 4K, the other two at 1080p. `image_picker` is gone: this
  screen was its only user.

---

## v1.12.9 — 15 October 2026 — Turn-by-turn navigation to the fire

App-only. The backend stays at v1.12.6. Implements PRD v12 §4.9 (route
optimisation and navigation) on the existing `DirectionsScreen`.

### Changes

**Root causes found**
- **Routes ignored traffic and favoured main roads.** Navigation used the
  public OSRM demo server: free-flow speed tables (a main road always looks
  fastest), no traffic, only its first route, no turn steps. Tested on a
  Pasay trip: OSRM said 278 s; Mapbox with live traffic said 473 s.
- **The map jumped.** Android delivers a GPS fix every 5 s unless an interval
  is asked for, and the dot animated each fix in 200 ms, so at 40 km/h it
  jumped about 55 m every 5 s. Three separate GPS streams (dot, progress,
  tracker) also disagreed, and the map turned by compass, which swings
  inside a vehicle.
- **Rerouting was fragile.** Two fixes over 50 m off triggered it whatever
  the GPS accuracy was, then a fixed 30 s wait. Progress searched the whole
  route each fix and could jump backwards. Failures were silent, and requests
  were not sequenced.

**Added**
- **Routing from Mapbox Directions** (`lib/navigation/routing_service.dart`),
  using the public token the app already ships for its tiles.
  - Profile `driving-traffic`: live traffic in the times, up to three
    routes, turn steps with street names, and congestion per stretch.
  - `max_width=2.5`: roads tagged narrower than a fire truck are skipped,
    while residential streets stay in.
  - When moving, the request carries the truck's heading, so a new route
    starts the way it is already going.
  - OSRM is the fallback when Mapbox fails (no token, quota, network). Its
    routes are never labelled as traffic-aware.
  - Shelters use Mapbox `walking`.
  - Both providers share one parser (`nav_route.dart`), since their answers
    have the same shape.
- **Turn-by-turn.**
  - A banner shows the next maneuver: a drawn arrow, the distance ("250 m")
    and the instruction ("Turn left onto Taft Avenue"). A "Then …" line
    appears when a second turn follows within 100 m.
  - The time left, distance left and arrival clock count down. Times come
    from the provider's own per-step times, so they're traffic-aware with
    Mapbox.
- **Voice** (`flutter_tts`, the phone's own text-to-speech, offline).
  - Each maneuver is said once 300 m ahead (60 m on foot) and once at it,
    plus the first instruction and arrival.
  - It plays as navigation audio, so music ducks under it.
  - On/off toggle, remembered.
- **Alternatives.** Before Start, every route offered is on the map: the
  chosen one in blue, the others grey. A list shows time, distance and
  main road for each, with "Fastest" marked; tap one to take it.
  - Live traffic is drawn over the chosen route only: amber for slow, red
    for heavy, dark red for severe. Grey always means "another route",
    never traffic.
  - The card says "Times include live traffic." only when that's true.
    Otherwise it says "No live traffic data — times are estimates."
- **Smooth movement.**
  - While navigating, GPS is asked for a fix every second at best accuracy
    (`LivePosition` precise mode). The dot and camera glide across the
    whole second.
  - The dot sits low on the screen so the road ahead shows.
  - The dot is drawn on the road when the fix agrees with it (within its
    accuracy, at most 20 m). Otherwise it's drawn where the GPS says, so a
    real wrong turn is visible.
- **Hybrid rotation** (PRD §4.9.4). While moving, the road's direction
  turns the map; standing still, the compass does. The existing compass
  button forces north-up.
- **Re-centre.** Moving the map by hand stops the following, and a
  Re-centre button appears. It brings back the navigation view (latest
  position, navigation zoom, heading-up). The dot and route keep updating
  meanwhile.
- **Rerouting** (`NavigationController`).
  - Triggers when off by more than the larger of 35 m and 1.5× the fix's
    accuracy (capped at 80 m), on two usable fixes at least 3 s apart.
  - Fixes worse than 50 m are ignored, and the card says the GPS is weak.
  - One request at a time. A destination change or retry supersedes it,
    and a late answer for a superseded request is dropped.
  - After a failure, the last route stays and the card says so; retries back
    off 5–60 s. With no route at all, a dashed straight line is shown,
    labelled as one, while a real route is retried.
  - Progress searches near the last position, and the next maneuver never
    moves backward.
- **The destination follows the incident.** When opened from an incident,
  its centre is read again every 30 s; if more reports moved it by over
  30 m, the route follows.

**Modified**
- The incident screens' ETA labels (responder and coordinator) use the same
  routing service, with a one-minute / 50 m cache (`DriveTime`). They no
  longer call the OSRM demo every 6 s.

### Files Changed
- New: `lib/navigation/` (`nav_route.dart`, `routing_service.dart`,
  `instructions.dart`, `navigation_controller.dart`, `voice_guide.dart`),
  `lib/widgets/maneuver_arrow.dart`, `test/navigation_test.dart`.
- `lib/screens/directions_screen.dart` (the navigation UI on the
  controller), `lib/location/live_position.dart` (precise mode, full fixes),
  `lib/location/route_progress.dart` (search window),
  `lib/widgets/you_are_here.dart` (injectable streams, navigation view,
  smooth animation, hybrid heading).
- `lib/screens/responder/responder_incident_screen.dart`,
  `lib/screens/subadmin/subadmin_incident_command_screen.dart` (ETA via
  `DriveTime`; route opens with the incident id),
  `responder_incident_report_screen.dart`,
  `subadmin_incident_report_screen.dart` (incident id).
- `test/directions_live_test.dart` (rewritten for the new screen).
- `pubspec.yaml`: `flutter_tts`, version 1.12.9.

### Database Changes
None.

### API Changes
None to RepLiT's API. New outbound calls from the app to
`api.mapbox.com/directions/v5`, using the existing public `MAPBOX_TOKEN`.

### Testing
- Parser: routes, step positions in order, congestion, walking pace,
  multi-name roads, empty geometry dropped. Also checked against a live
  Mapbox answer for a Barangay 76 → Pasay City Hall trip: 2 routes, steps in
  order, a residential street (Padre Vergel) in the route.
- Instructions: turns, forks, end of road, roundabouts, departure,
  arrival, rounded distances.
- Routing service: Mapbox parameters (profile, alternatives, steps,
  `max_width`, bearings); fallback to OSRM, which never claims traffic;
  OSRM only without a token; walking; an error, never an invented route,
  when nobody answers.
- Controller: next maneuver and distance; no going back past a turn;
  fastest chosen and switching; reroute only after two usable fixes 3 s
  apart, from where they are and the way they head; poor GPS ignored; the
  dot drawn on the road only within accuracy; a late answer dropped; a
  failed reroute keeps the route, says so, backs off and retries; voice
  says each cue once and nothing before Start; a straight line, then a
  real route.
- Screen: countdown on foot and by road; the walked part fades; the
  off-route note; Start, Stop, compass; alternatives and switching;
  traffic and no-traffic notes; banner and voice counting down and
  advancing; Re-centre after a drag; destination follows the incident;
  arrival.
- Result: **all app tests pass**; `flutter analyze` clean.
- **Not field-tested.** Smoothness, GPS behaviour, rerouting thresholds and
  voice timing on a real phone in a moving vehicle still need a drive test.

### Known limits
- Traffic comes from Mapbox. Coverage in Pasay is partial: one probe route
  had live data and the other had none. When none exists, the app says
  so.
- `max_width` only skips roads whose width is tagged in OpenStreetMap.
  Untagged narrow alleys can still appear.
- Mapbox's free tier is 100,000 requests a month. Each route request or
  reroute is one, plus the cached ETA labels.
- PRD §4.9.2's record of the chosen route (`route_choices` table,
  `POST /routes/choose`) is not built. That needs a backend change.

---

## v1.12.8 — 15 October 2026 — The REPLIT (MAIN) pass 4 design, and a new launcher icon

App-only. The backend stays at v1.12.6. The full account — which Figma
screens are built, which wait for a feature, and why — is
`docs/figma-pass4.md`.

### Changes

**Modified — one visual system from the pass 4 Figma**
- **Icons.** Every icon is Material Symbols Rounded, filled (Fill 1,
  weight 400), from a 26 KB font cut down to the 108 icons the app draws
  (`assets/fonts/app_symbols.ttf`, `AppIcons`). check, close, add and the
  chevrons stay strokes. `tool/symbols/` rebuilds both from `icons.txt`.
- **Colours.** Text steps down from `#F3F3F3` to `#8A8A8A` and no further;
  card edges are the PRD hairline; fields, switches, secondary buttons and
  progress tracks get a 3 : 1 control edge; warning `#FFB020`, info
  `#5B93F5`, police text violet-300.
- **Status.** Status pills are tinted, 11 px and sentence case. An
  incident's status has the Lifecycle chip's tone: amber needs a decision or
  a record, blue verified, red under way, green out, grey off the feed.
  Staff screens use the PRD words ("En route", "Report pending" — it read
  "REPORT DUE").
- **Tab bar.** Filled glyphs, a pill with a coral edge on the selected tab,
  a white ring on the SOS disc on its own screen. A screen reader hears
  "Hotlines, tab 2 of 5" and can now activate a tab.
- **Lists fade at their edges** only where there is more to scroll to:
  Hotlines, Guides, Profile, My duty, the coordinator queue, the citizen
  report review, the Post-Incident Report.
- **Maps.** Markers are the design's rounded squares with white glyphs on
  darker category colours, a white edge and a dark plate, 48 px to tap and
  named for screen readers; a live Area pulses. Layer chips get a check when
  on. The places' panels follow the glass rules (stronger over the
  OpenStreetMap fallback, solid under high contrast). You are a coral dot.
- **Forms.** Labels are sentence case above each field; "Use email
  instead", "Forgot password?" and "Create account" are text links with
  44 px targets; hotline filters are 36 px chips with a check.
- **Motion.** Buttons give under a finger; sheets and dialogs open in
  280 ms and close in 200 ms over a darker scrim; the live pulse and every
  decorative fade stop when the phone asks for reduced motion.

**Modified — launcher icon**
- Pass 4 Treatment A: the orange flame and white pin on the dark ground with
  a soft coral glow, as adaptive vector layers taken from the Figma masters,
  a monochrome layer for Android 13+ themed icons, and legacy square and
  round icons for older launchers.

**Unchanged**
- Every request, permission, status transition and screen flow. Screens the
  design draws for features the app does not have yet (Didit, route choice,
  merge, staff profile and history) are listed in `docs/figma-pass4.md`, not
  built.

### Files Changed
- New: `lib/widgets/app_icons.dart` (generated), `motion.dart`,
  `scroll_fade.dart`, `map_marker.dart`, `map_glass.dart`;
  `assets/fonts/app_symbols.ttf`, `assets/fonts/LICENSE-material-symbols.txt`;
  `tool/symbols/` (`build_font.py`, `icons.txt`, `README.md`);
  `android/app/src/main/res/drawable/ic_launcher_foreground.xml`,
  `ic_launcher_monochrome.xml`, `drawable-v26/ic_launcher_background.xml`,
  `mipmap-*/ic_launcher_round.png`; `docs/figma-pass4.md` and its
  screenshots; tests `nav_bar_test.dart`, `scroll_fade_test.dart`,
  `map_marker_test.dart`.
- Removed: the bitmap tab glyphs (`assets/design/nav-{map,hotlines,guides,profile}.png`)
  and `test/nav_icons_test.dart`; the raster launcher foregrounds and the
  `ic_launcher_background` colour.
- `lib/theme.dart`, `lib/widgets/design.dart`, `app_nav_bar.dart`,
  `you_are_here.dart`, `incident_map.dart`; every screen's icons; the map,
  Track It Live, sign in, the staff dashboards and lists.
- `pubspec.yaml`: the `AppSymbols` font; version 1.12.8.

### Database Changes
None.

### Testing
- `flutter analyze`: no issues. `flutter test`: 356 passed.
- New: the tab bar's selection, semantics, disc ring and reduced motion; the
  scroll fade in every scroll state, taps passing through it, the last row
  clearing it; the marker's surface, size, target, name, pulse and contrast.
- Tests that pinned the old uppercase tags, token values and status colours
  now pin the new ones.
- Installed on a Pixel 7 emulator (Android 15): the launcher icon with
  themed icons off and on, Sign in and Create account. Not checked on a
  physical phone or a Samsung launcher.

---

## v1.12.7 — 12 October 2026 — Trucks travelling together share one marker

App-only. The backend stays at v1.12.6.

### Changes

**Added**
- **Merged truck markers on Track It Live** (the resident's live tracker).
  Trucks whose markers would overlap at the current zoom share one marker:
  the truck in its agency's colour, a second disc peeking out behind it, and
  the count at the top right ("2", "3" … "9+"). When the group mixes agencies
  (Fire Volunteer and BFP), the disc behind takes the other agency's colour.
  A group whose trucks have all lost their location is greyed.
- Grouping is by distance **on screen**, not by road. Trucks in convoy merge;
  as the resident zooms in, or the trucks spread out, they split back into
  their own markers. Regrouped on every camera move and every frame of a
  truck's glide. A group never spreads wider than the merge radius (44 px)
  around its centre, so the marker sits where its trucks are, not between two
  far-apart ones (`lib/widgets/unit_groups.dart`).
- **Tapping a merged marker zooms in until its trucks separate.** Trucks
  parked within 30 m of each other, which no zoom would separate, are listed
  instead ("2 TRUCKS HERE": name, brigade, "Location lost" when stale).
- A screen reader reads a merged marker as "3 trucks: Apollo, Hermes, Ares".

**Unchanged**
- The sheet below the map still lists every truck on its own row. Only the
  map merges.

### Files Changed
- New: `lib/widgets/unit_groups.dart` (`groupOnScreen`, `UnitGroupMarker`),
  `test/unit_groups_test.dart`.
- `lib/screens/live_update_screen.dart`: the units layer groups, draws and
  opens merged markers.
- `test/track_it_live_test.dart`: the "one marker per truck" case now spaces
  its trucks apart; new cases for trucks together.
- `pubspec.yaml`: version 1.12.7.

### Database Changes
None.

### API Changes
None.

### Frontend Changes
Residents: fewer, clearer truck markers when several trucks come together.

### Testing
- Grouping: far apart → a marker each; overlapping → one; a five-truck convoy
  splits rather than drawing one marker far from its ends; a truck joins the
  nearest group; nothing in → nothing out; the count stops at 9+.
- The merged marker: count at the top right, its spoken label, tappable.
- Track It Live: three trucks together → one marker reading 3, labelled with
  all three names, every truck still in the sheet; two trucks apart → a
  marker each; tapping two parked trucks lists them with their brigade.
- Result: **341 app tests pass** (9 new), `flutter analyze` clean.

### Regression Check
Full suite passes. A single truck's marker is exactly as before.

---

## v1.12.6 — 7 October 2026 — Notifications outside the app, a fire alarm, and taps that open

Needs backend v1.12.6 (`replit-backend`) for the new-fire alert and the alarm
channel, and Render's `FCM_CREDENTIALS_JSON` for any push at all.

### Changes

**Added**
- **The fire alarm.** Two notification channels, made when the app opens
  (`MainActivity.kt`):
  - **Fire alerts** rings with the app's own fire alarm
    (`res/raw/fire_alarm.wav`: three rising whoops, about 2.3 s, synthesized
    for RepLiT), vibrates, and shows on the lock screen;
  - **Updates** uses the phone's own tone.
  The server picks the channel: a new fire for staff, a neighbour's first
  alert, or an alarm request rings the alarm. With the app open, the same
  pushes play the same alarm (`SoundCues.playFireAlarm`). It plays as a
  notification, so it follows the notification volume and the silent switch.
- **Every notification opens what it is about** (`NotificationRouter`), the
  same way from the phone's shade, from the banner while the app is open
  (**OPEN**), and from a row in **Alerts**:
  - a new fire → the incident. A responder lands where Verify and Respond are;
    a coordinator lands where their dashboard would send them for its state.
  - a fire nearby → "Do you see it too?" for a resident, the incident for
    staff;
  - news about your report → its live tracker;
  - an alarm request → BFP's alarm queue (the incident for others).
- **Alerts**: a **New fire** label; a chevron on rows that lead somewhere;
  "There is nothing to open for this one." when a row has nowhere to go.
- A status-bar icon (a flame) in place of the white square the launcher icon
  made, tinted in the accent.

**Modified**
- The in-app banner for a fire is red and stays 12 s; others stay 6 s.
- A neighbour alert arriving with the app open goes through the same router,
  so a staff member near a fire lands on the incident, not the resident's
  question.

### Files Changed
- New: `lib/api/notification_router.dart`, `test/notifications_test.dart`,
  `assets/sounds/fire_alarm.wav`, `android/app/src/main/res/raw/fire_alarm.wav`,
  `android/app/src/main/res/raw/keep.xml` (the release build's resource
  shrinker would otherwise drop the sound and icon),
  `android/app/src/main/res/drawable/ic_stat_replit.xml`.
- `android/app/src/main/kotlin/com/m2stz/replit/MainActivity.kt` (the
  channels), `android/app/src/main/AndroidManifest.xml` (default channel, icon,
  colour), `android/app/src/main/res/values/colors.xml`.
- `lib/api/push_service.dart` (alarm in the foreground, OPEN, everything
  through the router), `lib/screens/notifications_screen.dart`,
  `lib/sound/sound_cues.dart`.
- `pubspec.yaml`: version 1.12.6.

### Database Changes
None.

### API Changes
Reads the new `incident_new` push and Alerts type (backend v1.12.6). Nothing
else changes.

### Frontend Changes
Everyone: notifications ring, look like RepLiT's, and open where they belong.
Staff: a new fire now arrives as a notification with the alarm, with the app
closed too.

### Testing
- Where each type leads, for a citizen, a responder (fire and police), Fire
  Volunteer, BFP and barangay coordinators. Older staff types still open the
  incident; a test push and unknown types open nothing.
- Which types ring the alarm, and which notifications have something to open.
- The router opens nothing when the account cannot be read, or for an
  observer coordinator.
- Alerts: the New fire label and the chevron only on rows that lead
  somewhere; a tap marks the row read and opens it; a row with nowhere to go
  only marks read; a row that cannot be opened says so.
- A release build compiles the channels, and the APK carries the alarm and
  the icon.
- Result: **332 app tests pass** (14 new), `flutter analyze` clean.

### Regression Check
Full suite passes. Pushes from a backend that names no channel go to
**Updates**, as before but under RepLiT's own name.

---

## v1.12.5 — 5 October 2026 — AI summaries for coordinators

Needs backend v1.12.5 (`replit-backend`).

### Changes

**Added**
- **Menu → AI summaries** for Fire Volunteer and BFP coordinators
  (`lib/screens/subadmin/ai_summaries_screen.dart`).
  - A list of **"Summarized incident — 10/5/2026"** (the Philippine day the
    summary was written), with the area and the teams that filed, newest
    first.
  - Nobody asks for a summary: the AI writes one when a team files and
    rewrites it when another does. One still being written shows
    **Writing** (or **Updating**, with the older one readable meanwhile), and
    the list checks back by itself every 10 seconds, up to six times. Pull to
    refresh as well.
  - Tapping one opens it as a **note**: the summary, which model wrote it and
    when, and a reminder to check it against the teams' reports.
  - **Download PDF** opens the report in the phone's browser, which saves it
    to Downloads. The app gets a five-minute link first, since the browser
    cannot sign in. The PDF is made at download, so it always includes every
    report filed by then. An incident with no summary still has its PDF.
- `ApiClient`: `getAiSummaries`, `getReportLink`.

### Files Changed
- New: `lib/screens/subadmin/ai_summaries_screen.dart`,
  `test/ai_summaries_screen_test.dart`.
- `lib/widgets/staff_shell.dart`: `StaffPage.summaries` and the AI summaries
  item (Fire Volunteer and BFP coordinators only; the server refuses
  observers).
- `lib/api/api_client.dart`: the two calls.
- `pubspec.yaml`: version 1.12.5.
- `test/staff_shell_test.dart`: AI summaries for fire coordinators, not
  responders or observer coordinators.

### Database Changes
None.

### API Changes
Uses `GET /ai-summaries`, `POST /incidents/{id}/report-link` and the
browser's `GET /incidents/{id}/report-download` (backend v1.12.5).

### Frontend Changes
Coordinator: menu → AI summaries. Responder: nothing new.

### Testing
- The date is the Philippine day, M/D/YYYY (5:30 PM UTC on the 4th → 10/5).
- The list: title, area and teams; Writing until it arrives, the list
  checking back by itself and stopping once nothing is owed; Updating and
  No summary; empty; the server's refusal in its own words.
- The note: the summary, model and time; Download PDF asks for the link and
  hands the browser the full address. An incident with no summary still
  downloads.
- The menu: AI summaries for Fire Volunteer and BFP coordinators, not for
  responders or a barangay coordinator.
- Result: **318 app tests pass**, `flutter analyze` clean.

### Regression Check
Full suite passes. The rest of the menu is unchanged.

---

## v1.12.4 — 5 October 2026 — Coordinators make their responders' accounts

Needs backend v1.12.4 (`replit-backend`), and its migration applied first.

### Changes

**Added**
- **Menu → Responders** for coordinators (Fire Volunteer and BFP): where a
  responder's account comes from (`lib/screens/subadmin/team_screen.dart`).
  - The roster: name, sign-in address, **On a run** / **Deactivated**.
  - **New responder**: first name, surname, optional mobile; the address it
    makes is shown as the name is typed (`jdelacruz.resfir@replit.com`,
    numbered after the surname when taken — the server decides).
  - **Account ready**: the address and a generated password, shown once, with
    Copy — to hand over in person.
  - Per responder: **Reset password** (a new one, shown once) and
    **Deactivate** / **Reactivate** (asks first; says when a live response
    will be released).
- `ApiClient`: `getTeamResponders`, `previewResponderEmail`,
  `createResponder`, `resetResponderPassword`, `deactivateResponder`,
  `reactivateResponder`.

### Files Changed
- New: `lib/screens/subadmin/team_screen.dart`, `test/team_screen_test.dart`.
- `lib/widgets/staff_shell.dart` — `StaffPage.team`, the Responders item.
- `lib/api/api_client.dart` — the six calls.
- `pubspec.yaml` — version 1.12.4.
- `test/staff_shell_test.dart` — Responders for coordinators only.

### Database Changes
None here (the backend adds `users.is_active` and friends).

### API Changes
Uses the new `/team/responders` endpoints (backend v1.12.4).

### Frontend Changes
Coordinator: menu → Responders. Responder: nothing new to do. A deactivated
account's session stops working (back to the sign-in screen), and signing in
then says "This account has been deactivated. Ask your coordinator to
reactivate it."

### Testing
- The roster shows who is on a run and who is deactivated, and the count
  active.
- New responder: the address appears as the name is typed; Create shows the
  address and password once; the new responder is then listed.
- Deactivate asks first (and says a live response will be released), then
  turns the account off.
- The menu offers Responders to coordinators, not to responders.
- Result: **309 app tests pass**, `flutter analyze` clean.

### Regression Check
Whole app suite passes; nothing else changed.

---

## v1.12.3 — 1 October 2026 — One console for responders and coordinators; Done right after fire out

App only: no backend or API change (the backend stays at 1.12.1).

### Changes

**Modified — responder and coordinator: one consistent console**
- Every staff screen now sits in the same frame (`lib/widgets/staff_shell.dart`,
  `StaffScaffold`): a top bar with Back (or the mark on a dashboard), the
  screen's name, a **RESPONDER** or **COORDINATOR** tag under it, the bell and
  the **menu**. The same menu opens from every screen — including the
  incident, report review, command and Post-Incident Report screens, which had
  none before (only the dashboards did).
- One menu (`StaffDrawer`) for everyone: name, role tag, team and agency, then
  Dashboard and Incidents; **My duty** for a responder; **Pending reports** for
  a coordinator (with the count owed); **Alarm requests** for BFP (with the
  count pending); Log out. Choosing a section goes back to the dashboard and
  opens it from there, so Back from any section is the dashboard.
- Responders land on the same dashboard as coordinators (counts and the live
  map). The Duty screen is "My duty" in the menu; the responder-only bottom
  tab bar (Duty / Map / RUN / Unit / Profile) is gone — it switched to a
  different navigation on the Map tab and opened the citizen profile.
- The per-screen settings cog, account sheet and log-out copies are replaced
  by the one menu and one sign-out (`staffSignOut`), which also stops location
  sharing.
- Staff screens draw with the same REPLIT x DAWI palette as the citizen ones
  (solid `#1D1D1D` cards on `#424242` edges; the old `AppColors` ground
  constants now carry the DAWI values).
- The back chevrons drawn over the report photo are gone (Back is in the bar);
  the command screens' map sits under the bar instead of under the status bar.
- The driver/crew boxes on the command screens grow with a large font instead
  of clipping it.

**Modified — citizen: the finished screen comes next at fire out**
- When the resident is on Track It Live and their report's fire is out (or it
  was not confirmed), the app takes them straight to the report's finished
  screen — "Report done · Fire out" with **Done** — instead of leaving them to
  back out to find it. If the report screen is underneath it is brought
  forward and updated at once; otherwise it replaces the live screen. A report
  already finished with, opened again from Your reports, is left as it ended.

### Files Changed
- New: `lib/widgets/staff_shell.dart`; removed: `lib/widgets/responder_nav_bar.dart`.
- Staff: `lib/screens/responder/responder_home_screen.dart`,
  `responder_duty_screen.dart`, `responder_incidents_screen.dart`,
  `responder_incident_report_screen.dart`, `responder_incident_screen.dart`;
  `lib/screens/subadmin/subadmin_dashboard_screen.dart`,
  `subadmin_home_screen.dart`, `subadmin_incident_report_screen.dart`,
  `subadmin_incident_command_screen.dart`, `pending_reports_screen.dart`,
  `post_incident_report_screen.dart`; `lib/screens/bfp/bfp_dashboard_screen.dart`,
  `bfp_alarm_requests_screen.dart`; `lib/screens/role_gate.dart`.
- Citizen: `lib/screens/live_update_screen.dart`,
  `lib/screens/report_status_screen.dart`.
- `lib/theme.dart` — `AppColors` ground on the DAWI values.
- `pubspec.yaml` — version 1.12.3.
- Tests: `test/staff_shell_test.dart` (new), `test/track_it_live_test.dart`,
  `test/responder_duty_test.dart`.

### Database Changes
None.

### API Changes
None.

### Frontend Changes
Responder: dashboard (now the home), My duty, incidents, report, incident.
Coordinator (Fire Volunteer and BFP): dashboard, incidents, report review,
command, pending reports, Post-Incident Report, alarm requests. Citizen:
Track It Live → the finished screen.

### Testing
- A responder gets the RESPONDER tag and Dashboard / Incidents / My duty; a
  coordinator the COORDINATOR tag, their team line and Pending reports; BFP
  also Alarm requests.
- Inside an incident: Back, the same tag and the same menu; Dashboard from the
  menu returns home; Back returns to the dashboard.
- Fire out on the resident's own report goes straight to the finished screen
  with Done; a report already finished with stays on Track It Live.
- Staff screens rendered off-device (both dashboards, the open menu for each
  role, the coordinator command screen) and checked.
- Result: **306 app tests pass**, `flutter analyze` clean.

### Regression Check
The whole suite passes. The Duty test now reads the screen's name from the
top bar ("MY DUTY") and checks the RESPONDER tag; nothing else changed.

---

## v1.12.2 — 1 October 2026 — REPLIT x DAWI colours; sheets that drag out of the way

App only: no backend or API change (the backend stays at 1.12.1).

### Changes

**Modified — colours (REPLIT x DAWI Figma, file `yTInpc7mWlTug0PQzKiW0L`)**
- Dark palette (`AppPalette.dark`): cards and rows are solid `#1D1D1D`
  (SURFACE/grey-500) on `#424242` hairlines (BACKGROUND/grey-400), not the
  overhaul's translucent glass; `#4A4A4A` for the stronger edge; the tab bar
  and map sheets on the `#131313` ground; secondary text `#C9C9C9`.
- Agency colours, app-wide: police violet `#8B5CF6` (was blue), medical teal
  `#14B8A6` (was green), barangay amber `#FFB020`; map water (hydrants,
  cisterns, bodies of water) one blue `#5B93F5`; shelters `#22C55E`.
- Icon wells: each accent's deep 900 shade with a white glyph (fire
  `#6B3C2B`, police `#3A2767`, medical `#084D46`, barangay `#6B4A0D`, shelter
  `#0E5327`) — `IconWell`, the map sheet rows, report details, hotlines,
  guides, Track It Live. The light theme keeps its washes.
- Map: a live incident marker is the fire's coral on a white edge; layer
  chips are washed and edged in their colour when on; the location card's
  well is the coral gradient; the areas sheet is the design's 50% glass over
  a 9px blur, with a coral LIVE and coral confidence bars.
- Track It Live: the "Your report is live" banner and the incident circle
  are coral (they were the risk-zone red).
- Grab handles are the design's 80 × 4.

**Added — sheets that drag out of the way**
- Map ("AREAS SHEET"): drag the sheet down — from anywhere on it — and it
  folds to its title just above the tab bar, so the map is clear; drag it up
  or tap the title to open it again. A tap on a row still opens the row.
  (`lib/widgets/drag_down_sheet.dart`.)
- Track It Live: the sheet drags down to its status line (pulling the list
  down from its top does it too, as does tapping the handle) and snaps open
  or folded.

### Files Changed
- `lib/theme.dart` — DAWI dark palette, agency colours, `wellFor`, `glyphOn`,
  `water`.
- `lib/widgets/design.dart` — `IconWell` wells, `SheetHandle` size.
- `lib/widgets/drag_down_sheet.dart` — new.
- `lib/screens/map_screen.dart`, `lib/screens/live_update_screen.dart`,
  `lib/screens/call_screen.dart`, `lib/screens/sos_report_screen.dart`,
  `lib/screens/guide_screen.dart`, `lib/screens/guide_detail_screen.dart`,
  `lib/models/hotline.dart`.
- `pubspec.yaml` — version 1.12.2.
- Tests: `test/drag_down_sheet_test.dart`, `test/dawi_palette_test.dart` (new);
  `test/map_screen_test.dart`, `test/track_it_live_test.dart`.

### Database Changes
None.

### API Changes
None.

### Frontend Changes
Citizen: Map, Track It Live, report details, hotlines, guides, and every
screen drawn with the shared panels and wells. Staff screens that use the
shared agency colours show police violet and medical teal too.

### Testing
- The areas sheet folds when dragged from a row, keeps its title reachable,
  hides its rows from taps while folded, and reopens on a tap of the title
  or a drag up; a short drag springs back; a tap on a row still lands.
- The Track It Live sheet folds to its status line and the handle reopens it.
- The palette matches the DAWI tokens; wells are the 900 shades with white
  glyphs; the light theme keeps washes.
- Screens rendered off-device (map open and folded, Track It Live open,
  folded and scrolled, hotlines) and compared with the Figma frames.
- Result: **299 app tests pass**, `flutter analyze` clean.

### Regression Check
The whole suite passes unchanged apart from the two tests added to
`map_screen_test.dart` and `track_it_live_test.dart`.

---

## v1.12.1 — 30 September 2026 — Who verified a fire, and for which organization

### Changes

**Added**
- **Citizen — Track It Live**: a "Verified by Hercules Fire Brigade" row under
  the status rail once the report is verified, with how long ago. The team
  only, never the person's name (the server sends none).
- **Staff — who verified and their team**: the responder and coordinator
  report screens' VERIFIED BY now read "Ramon Dizon · Hercules Fire Brigade";
  the responder incident screen and the coordinator command screen show
  "Verified by …" under the address.

**Unchanged, confirmed**
- The moving fire-truck marker on the reporter's Track It Live, for every
  responder and responding coordinator, from their first GPS fix.

### Files Changed
- `lib/models/tracking.dart` — `verifiedBy`, `verifiedByAgency`, `verifiedAt`.
- `lib/screens/live_update_screen.dart` — the Verified-by row.
- `lib/screens/responder/responder_status.dart` — `verifierLine`.
- `lib/screens/responder/responder_incident_report_screen.dart`,
  `lib/screens/responder/responder_incident_screen.dart`,
  `lib/screens/subadmin/subadmin_incident_report_screen.dart`,
  `lib/screens/subadmin/subadmin_incident_command_screen.dart`.
- `pubspec.yaml` — version 1.12.1.
- Tests: `test/verifier_line_test.dart` (new), `test/track_it_live_test.dart`.

### Database Changes
None.

### API Changes
Reads the new optional fields from backend v1.12.1 (`verified_by*` on the
incident detail and the tracking snapshot). Against an older backend they are
absent and nothing new is shown.

### Frontend Changes
Citizen: Track It Live. Responder: incident screen, report screen.
Coordinator: review screen, command screen.

### Testing
- The resident sees which team verified it, with the time; someone who did not
  report it is not told.
- `verifierLine`: name and team; agency fallback; Admin; nothing before
  verification.
- Result: **280 app tests pass**, `flutter analyze` clean.

### Regression Check
Whole app suite passes, including every existing Track It Live test (truck
markers, stale units, polling, background). No existing test changed.

---

## v1.12.0 — 30 September 2026 — Verify, Respond, Reject; zoomable photos; routing to the fire

### Changes

**Added**
- **Verify for responders**: a new report can be verified by a responder
  (incident screen "VERIFY THIS INCIDENT", report screen "VERIFY — IT IS A REAL
  FIRE"), not only by a captain. Verifying sends nobody.
- **Respond for coordinators**: the coordinator review screen offers "RESPOND —
  I'M GOING" once an incident is verified and opens the command screen; the
  command screen offers Respond, Mark arrived, and Reject while on the way. A
  responding coordinator shares their location like a responder.
- **Zoomable report photo** (`PhotoViewer`): tap the photo on the responder and
  coordinator report screens for full screen; pinch or double-tap to zoom, drag
  to pan, close to return. The original photo is only displayed.
- **Route to the fire**: "ROUTE TO THE FIRE" on the responder incident screen,
  both report screens and the coordinator command screen opens road directions
  (the live navigation screen, now with a fire mode): from the phone's live GPS
  to the incident, driving time from the road route, counting down, re-routing
  when off the route, "You are at the fire" within 100 m.
- **Live staff screens** (`LiveRefresh`): the responder and coordinator
  dashboards, feeds and incident screens re-read the moment the server reports
  a change on the incident's or the agency's socket channel, so one person's
  verify, respond or reject shows on everyone else's screen within a second.

**Modified**
- Coordinator review: VERIFY / REJECT for a new report; RESPOND, FIRE OUT,
  REJECT once verified or on the way; FIRE OUT only once someone is on scene.
  "ACCEPT — WE'RE COMING TOO" is replaced by RESPOND.
- The responder feed shows OPEN on new reports too (to verify them).
- A refused action (the screen was behind) now re-reads the screen instead of
  leaving the stale button up.
- Directions no longer invent a starting point: with location off or refused,
  the screen says so, offers Try again, and draws no route. A citizen's shelter
  route may still start from where the report was sent.

**Fixed**
- The disabled "FOR SUB ADMIN ONLY" button on the responder report screen is
  gone; it blocked the action responders now have.

### Files Changed
- New: `lib/api/live_refresh.dart`, `lib/widgets/photo_viewer.dart`,
  `CHANGELOG.md`.
- `lib/api/api_client.dart` — `verifyIncident` (replaces `acceptIncident`);
  `selfDispatch` documented as Respond.
- `lib/screens/directions_screen.dart` — `DirectionsTo.fire`,
  `openRouteToFire`, driving pace, 100 m arrival, no-location state.
- `lib/screens/responder/responder_incident_screen.dart`,
  `lib/screens/responder/responder_incident_report_screen.dart`,
  `lib/screens/responder/responder_incidents_screen.dart`,
  `lib/screens/responder/responder_home_screen.dart`.
- `lib/screens/subadmin/subadmin_incident_report_screen.dart`,
  `lib/screens/subadmin/subadmin_incident_command_screen.dart`,
  `lib/screens/subadmin/coordinator_nav.dart`,
  `lib/screens/subadmin/subadmin_home_screen.dart`,
  `lib/screens/subadmin/subadmin_dashboard_screen.dart`,
  `lib/screens/bfp/bfp_dashboard_screen.dart`.
- `pubspec.yaml` — version 1.12.0.
- Tests: `test/subadmin_test.dart` (v12 group replaces the v11 Accept group),
  `test/directions_live_test.dart` (fire routing).

### Database Changes
None in this repository. The backend's v1.12.0 migration lets responders
verify (see `replit-backend/CHANGELOG.md`).

### API Changes
Uses the new `POST /incidents/{id}/verify`; everything else it calls already
existed.

### Frontend Changes
Responder: incident screen, report screen, feed, dashboard. Coordinator (Fire
Volunteer and BFP): review screen, command screen, home list, dashboards.
Shared: directions (fire mode), photo viewer. Citizen screens unchanged.

### Testing
- Coordinator verify posts `/verify`; respond posts `/self-dispatch` and lands
  on the command screen; someone already responding is not offered Respond;
  reject offered while verified / on the way, not on scene.
- Command screen offers Respond and Reject while on the way.
- Photo opens full screen with zoom and closes.
- Route to the fire opens fire mode at the incident's coordinates; with
  location off it says so and draws no route.
- Fire routing: driving minutes from the road route count down; "You are at
  the fire" within 100 m.
- Live refresh: a socket change re-reads once per burst; responder GPS fixes
  do not.
- Result: **275 app tests pass**, `flutter analyze` clean.

### Regression Check
The whole app suite (citizen map, Track It Live, sign-up and login, phone
verification, maps, offline queue, responder tracker, Post-Incident Report)
passes. Citizen-facing screens were not changed; "On the way" now appears when
the first responder or coordinator responds, as the backend decides.
