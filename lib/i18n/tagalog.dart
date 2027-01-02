/// The resident's screens in Tagalog, at CEFR B1 (the 5 November issue list,
/// 1.5): everyday Metro Manila Tagalog in short sentences, keeping the English
/// words people use anyway — app, report, location, Settings, OK.
///
/// Each key is the exact English the screen passes to `t()`; `{name}` is a
/// value filled in after, and stays as it is in both. An English line with no
/// entry here shows in English. test/tagalog_test.dart fails for any `t()`
/// call in a resident's screen that is missing from this map.
///
/// For whoever reviews it: keep it plain. A word a resident would have to
/// stop and think about is the wrong word, however correct.
const Map<String, String> kTagalog = {
  'Your session has ended. Sign in again.':
      'Natapos na ang session mo. Mag-sign in ulit.',
  'If that email is registered, a reset link has been sent.':
      'Kung naka-register ang email na iyan, may reset link nang ipinadala.',
  'Failed to load notifications.': 'Hindi ma-load ang mga notification.',
  'Test notification sent.': 'Naipadala na ang test notification.',
  'Failed to load evacuation sites.': 'Hindi ma-load ang mga evacuation site.',
  'Failed to load incident areas.': 'Hindi ma-load ang mga area ng insidente.',
  'Failed to load your reports.': 'Hindi ma-load ang mga report mo.',
  'Could not reach the server.': 'Hindi ma-contact ang server.',
  'Your answer was not recorded.': 'Hindi naitala ang sagot mo.',
  'Could not save the language.': 'Hindi ma-save ang wika.',
  'Failed to load incidents.': 'Hindi ma-load ang mga insidente.',
  'Failed to load responders.': 'Hindi ma-load ang mga responder.',
  'Failed to load equipment.': 'Hindi ma-load ang mga kagamitan.',
  'Failed to load fire codes.': 'Hindi ma-load ang mga fire code.',
  'Failed to load alarm requests.': 'Hindi ma-load ang mga alarm request.',
  'Failed to load dispatches.': 'Hindi ma-load ang mga dispatch.',
  'Failed to load responder locations.':
      'Hindi ma-load ang lokasyon ng mga responder.',
  'Failed to load reports.': 'Hindi ma-load ang mga report.',
  'Failed to load pending reports.':
      'Hindi ma-load ang mga naghihintay na report.',
  'Failed to load your team.': 'Hindi ma-load ang team mo.',
  'Failed to load your responders.': 'Hindi ma-load ang mga responder mo.',
  '{n} reports': '{n} na report',
  'just now': 'ngayon lang',
  '{n} min ago': '{n} min ang nakalipas',
  '1 hour ago': '1 oras ang nakalipas',
  '{n} hours ago': '{n} oras ang nakalipas',
  '1 day ago': '1 araw ang nakalipas',
  '{n} days ago': '{n} araw ang nakalipas',
  'Language': 'Wika',
  'Fire Volunteer': 'Fire Volunteer',
  'BFP': 'BFP',
  'Medical': 'Medikal',
  'Police': 'Pulis',
  'Barangay': 'Barangay',
  'We cannot send texts right now. Try again later.':
      'Hindi kami makapagpadala ng text ngayon. Subukan ulit mamaya.',
  'We could not send the text. Try again in a minute.':
      'Hindi naipadala ang text. Subukan ulit pagkalipas ng isang minuto.',
  'On the way': 'Papunta na',
  'On scene': 'Nasa lugar na',
  'Fire out': 'Patay na ang sunog',
  'Not confirmed': 'Hindi nakumpirma',
  'Reported': 'Na-report',
  'Show email': 'Ipakita ang email',
  'Hide email': 'Itago ang email',
  'Show mobile number': 'Ipakita ang mobile number',
  'Hide mobile number': 'Itago ang mobile number',
  'LANGUAGE': 'WIKA',
  'Changes the words on every screen.':
      'Binabago ang mga salita sa bawat screen.',
  'Waiting for a responding agency to accept it.':
      'Naghihintay pang tanggapin ng isang ahensiya.',
  'A responding organization is checking it.':
      'Sinusuri na ito ng isang organisasyon.',
  'Responders checked it and found no emergency.':
      'Sinuri ito ng mga responder at walang nakitang emergency.',
  'Responders are on the way.': 'Papunta na ang mga responder.',
  'Responders are on scene.': 'Nasa lugar na ang mga responder.',
  'Responders have finished here.': 'Tapos na ang mga responder dito.',
  'Closed — it could not be confirmed as an incident.':
      'Sarado na — hindi ito nakumpirmang insidente.',
  'Joined to a neighbouring incident.': 'Isinama sa katabing insidente.',
  'Incident area': 'Area ng insidente',
  'Metro Manila': 'Metro Manila',
  'One report — no spread yet': 'Isang report pa lang — wala pang pagkalat',
  'Spread over 50 m': 'Kumalat nang higit 50 m',
  'Spread {m} m': 'Kumalat nang {m} m',
  'Confidence': 'Katiyakan',
  'Spatial agreement': 'Pagtutugma ng lokasyon',
  'Source credibility': 'Tiwala sa mga nag-report',
  'Reporters average {n}%': '{n}% ang average ng mga nag-report',
  'Progress': 'Progreso',
  'Step {n} of {of}': 'Hakbang {n} sa {of}',
  'You reported this — follow it': 'Ikaw ang nag-report nito — sundan ito',
  "You're {distance} away. Reports join this fire only from within 50 m. For another fire, use SOS.":
      '{distance} ang layo mo. Sumasali lang ang report sa sunog na ito mula sa loob ng 50 m. Para sa ibang sunog, gamitin ang SOS.',
  'I see it too — add my report': 'Nakikita ko rin — idagdag ang report ko',
  'Could not open the dialler for {number}.':
      'Hindi mabuksan ang dialer para sa {number}.',
  'Emergency hotlines': 'Mga emergency hotline',
  'Call for help': 'Tumawag ng tulong',
  'Tap to dial. No data or sign-in needed.':
      'I-tap para tumawag. Hindi kailangan ng data o sign-in.',
  'All hotlines': 'Lahat ng hotline',
  '{category} lines': 'Mga linya ng {category}',
  '{n} numbers': '{n} na numero',
  '{name}, {number}. Tap to dial.': '{name}, {number}. I-tap para tumawag.',
  'Toll-free nationwide': 'Libre saanman sa bansa',
  'Tap to dial': 'I-tap para tumawag',
  'My city': 'Lungsod ko',
  'Camera permission denied.': 'Hindi pinayagan ang camera.',
  'Could not start the camera.': 'Hindi masimulan ang camera.',
  'Could not capture the photo. Try again.':
      'Hindi nakuha ang litrato. Subukan ulit.',
  'Flash is not available on this camera.': 'Walang flash ang camera na ito.',
  'Step 2 of 3': 'Hakbang 2 sa 3',
  'SHOW THEM': 'IPAKITA SA KANILA',
  'Starting the camera': 'Binubuksan ang camera',
  'Camera unavailable': 'Hindi magamit ang camera',
  'A report needs a live photo of the scene.':
      'Kailangan ng report ang live na litrato ng lugar.',
  'Retry camera': 'Subukan ulit ang camera',
  'Location found': 'Nakita na ang lokasyon',
  'Location needed': 'Kailangan ang lokasyon',
  'Locating you…': 'Hinahanap ka…',
  'Geotagged': 'May geotag',
  'Take the photo': 'Kunan ng litrato',
  'Map layers': 'Mga layer ng mapa',
  'Then': 'Pagkatapos',
  'Re-center': 'Ibalik sa gitna',
  'Finding a new route from where you are…':
      'Naghahanap ng bagong ruta mula sa kinaroroonan mo…',
  'No live routing. Follow main roads toward the marker.':
      'Walang live routing. Sundan ang malalaking kalsada papunta sa marker.',
  'Weak GPS signal — your position may be off by {m} m.':
      'Mahina ang GPS — baka mali nang {m} m ang posisyon mo.',
  'GPS signal lost': 'Nawala ang GPS signal',
  'Showing your last known position. Directions resume when the signal returns.':
      'Ang huling alam na posisyon mo ang nakikita. Magpapatuloy ang directions kapag bumalik ang signal.',
  'Last known: {distance} from {place}':
      'Huling alam: {distance} mula sa {place}',
  'You are off the route. Finding a new one.':
      'Lumabas ka sa ruta. Naghahanap ng bago.',
  'No live traffic data — times are estimates.':
      'Walang live na traffic data — tantiya lang ang oras.',
  'This route is from the backup router, which cannot check street width.':
      'Galing sa backup router ang rutang ito, kaya hindi nito nasusuri ang lapad ng kalsada.',
  'Your location is off': 'Naka-off ang location mo',
  'Turn on location and allow RepLiT to use it, then try again.':
      'I-on ang location at payagan ang RepLiT na gamitin ito, saka subukan ulit.',
  'Try again': 'Subukan ulit',
  'You are at the fire': 'Nasa sunog ka na',
  'You have arrived': 'Nakarating ka na',
  'Route to the fire': 'Ruta papunta sa sunog',
  'Route to safety': 'Ruta papunta sa ligtas na lugar',
  'Finding the best route…': 'Hinahanap ang pinakamagandang ruta…',
  'Start': 'Simulan',
  ' · via {road}': ' · dadaan sa {road}',
  '~{n} min': '~{n} min',
  'Voice guidance on': 'Naka-on ang voice guidance',
  'Voice guidance off': 'Naka-off ang voice guidance',
  'Heading up — tap for north up':
      'Nakaharap sa direksiyon mo — i-tap para north up',
  'North up — tap for heading up':
      'North up — i-tap para nakaharap sa direksiyon mo',
  'Hydrants': 'Mga hydrant',
  'Bodies of water': 'Mga anyong-tubig',
  'Underground cisterns': 'Mga cistern sa ilalim ng lupa',
  'Water on the way': 'Tubig sa daan',
  'Show where a crew can draw water near the route.':
      'Ipakita kung saan puwedeng kumuha ng tubig malapit sa ruta.',
  'Could not load that layer.': 'Hindi ma-load ang layer na iyan.',
  'You are on scene. Marked arrived.':
      'Nasa lugar ka na. Naka-mark nang dumating.',
  'You are on scene.': 'Nasa lugar ka na.',
  'Could not mark arrived. Check signal.':
      'Hindi ma-mark na dumating. Tingnan ang signal.',
  'Sharing your location': 'Ibinabahagi ang location mo',
  '{distance} straight line': '{distance} tuwid na linya',
  '{distance}, about {n} min': '{distance}, mga {n} min',
  'Mark arrived': 'I-mark na dumating',
  'End navigation': 'Tapusin ang navigation',
  'Done': 'Tapos na',
  'the trip details': 'ang detalye ng biyahe',
  'the routes': 'ang mga ruta',
  'On foot': 'Lakad',
  'via {road}': 'dadaan sa {road}',
  'arrive {time}': 'darating nang {time}',
  ' via {road}': ' dadaan sa {road}',
  'Switched · {n} min': 'Lumipat · {n} min',
  'Keep to the coral line': 'Sundan ang coral na linya',
  'The old route is now the grey line': 'Ang lumang ruta na ang abuhing linya',
  'Same time': 'Parehong oras',
  'Tap the grey line to switch': 'I-tap ang abuhing linya para lumipat',
  'Another route: {title}. Switch to it': 'Ibang ruta: {title}. Lumipat dito',
  'Looking for an alternative…': 'Naghahanap ng ibang ruta…',
  'The coral line is still your route': 'Ang coral na linya pa rin ang ruta mo',
  'No other route right now': 'Walang ibang ruta sa ngayon',
  'Couldn\'t load a route': 'Hindi ma-load ang ruta',
  'The map still shows the fire and you. Try again, or drive there by sight.':
      'Nasa mapa pa rin ang sunog at ikaw. Subukan ulit, o pumunta roon nang nakatingin sa daan.',
  'Head to {place}': 'Pumunta sa {place}',
  'Turn-by-turn returns when a route loads':
      'Babalik ang turn-by-turn kapag may rutang na-load',
  'On your way': 'Papunta ka na',
  'Back': 'Bumalik',
  'Profile updated.': 'Na-update na ang profile.',
  'Could not save. Check your connection.':
      'Hindi ma-save. Tingnan ang connection mo.',
  'Your full name': 'Ang buong pangalan mo',
  'Date of birth': 'Petsa ng kapanganakan',
  'Edit profile': 'I-edit ang profile',
  'Select': 'Pumili',
  'Save changes': 'I-save ang mga pagbabago',
  'Fire': 'Sunog',
  'Health': 'Kalusugan',
  '{n} min': '{n} min',
  'General guidance, not medical advice. If someone is in danger, send an SOS or call 911 first.':
      'Pangkalahatang gabay ito, hindi payong medikal. Kung may nasa panganib, mag-SOS o tumawag muna sa 911.',
  'Call {number}': 'Tumawag sa {number}',
  'Call BFP · {number}': 'Tumawag sa BFP · {number}',
  'Knowledge base': 'Kaalaman',
  'Safety guides': 'Mga gabay sa kaligtasan',
  'Short steps to follow while help is on the way.':
      'Maiikling hakbang na susundin habang papunta ang tulong.',
  'All guides': 'Lahat ng gabay',
  '{n} lessons': '{n} na aralin',
  'Start here: {title}. Open the full guide.':
      'Dito magsimula: {title}. Buksan ang buong gabay.',
  'START HERE · {n} MIN READ': 'DITO MAGSIMULA · {n} MIN NA BASAHIN',
  '{title}, {n} minute read': '{title}, {n} minutong basahin',
  '{n} MIN': '{n} MIN',
  'Frequently asked': 'Mga madalas itanong',
  'In a real emergency': 'Sa totoong emergency',
  'Hold the SOS button, or dial a hotline directly. Do not wait if lives are at risk.':
      'Pindutin nang matagal ang SOS, o tumawag agad sa hotline. Huwag nang maghintay kung may buhay na nasa panganib.',
  'View emergency hotlines': 'Tingnan ang mga emergency hotline',
  'READY TO REPORT': 'HANDA NANG MAG-ULAT',
  'Hold for 2 seconds to start. Nothing is sent until you tap Send.':
      "Pindutin nang 2 segundo para magsimula. Walang maipapadala hangga't hindi mo pinipindot ang Ipadala.",
  'Location off — tap to turn on': 'Naka-off ang location — i-tap para i-on',
  'No signal — reports will wait': 'Walang signal — maghihintay ang mga report',
  'Connected, location on': 'Konektado, bukas ang lokasyon',
  'SOS. Press and hold for two seconds to start a report.':
      'SOS. Pindutin nang dalawang segundo para magsimula ng report.',
  'SOS': 'SOS',
  'Hold 2 seconds to send': 'Pindutin nang 2 segundo para i-send',
  'Keep holding': 'Huwag bitawan',
  'Let go to stay': 'Bitawan para manatili',
  'Only for real emergencies. A false alert takes a truck from someone who needs it.':
      'Para lang sa totoong emergency. Kumukuha ng trak ang maling alerto mula sa nangangailangan.',
  'No camera found on this device.': 'Walang camera sa device na ito.',
  'The camera could not start.': 'Hindi nagsimula ang camera.',
  'Could not take the photo. Try again.':
      'Hindi nakuha ang litrato. Subukan ulit.',
  'Camera only — photos from your gallery aren\'t accepted.':
      'Camera lang — hindi tinatanggap ang litrato mula sa gallery.',
  'A live photo is required: saved pictures are not accepted for your National ID.':
      'Kailangan ng live na litrato: hindi tinatanggap ang naka-save na litrato para sa National ID mo.',
  'Close camera': 'Isara ang camera',
  'Location lost': 'Nawala ang lokasyon',
  'Evacuation site': 'Evacuation site',
  'Could not add responders. Check your connection.':
      'Hindi makapagdagdag ng responder. Tingnan ang connection mo.',
  'Responders have your location and photo. Stay somewhere safe.':
      'Nasa mga responder na ang lokasyon at litrato mo. Manatili sa ligtas na lugar.',
  'A responding organization is checking it. Stay somewhere safe.':
      'Sinusuri na ito ng isang organisasyon. Manatili sa ligtas na lugar.',
  'Responders are at the fire. Follow their instructions.':
      'Nasa sunog na ang mga responder. Sundin ang mga utos nila.',
  'Resolved. Thank you for reporting.': 'Naayos na. Salamat sa pag-report.',
  'Joined to a neighbouring incident — the same responders have it.':
      'Isinama sa katabing insidente — parehong mga responder ang may hawak nito.',
  'your report': 'ang report mo',
  'Your area': 'Ang area mo',
  'YOUR REPORT IS LIVE': 'LIVE NA ANG REPORT MO',
  'Fold or open the incident details':
      'Itiklop o buksan ang detalye ng insidente',
  'Status': 'Status',
  'What happens next': 'Ano ang susunod',
  'No neighbours have confirmed yet': 'Wala pang kapitbahay na kumumpirma',
  'No nearby citizens have confirmed yet':
      'Wala pang kalapit na mamamayang kumumpirma',
  'Seen by 1 nearby citizen': 'Nakita ng 1 kalapit na mamamayan',
  'Seen by {n} nearby citizens': 'Nakita ng {n} kalapit na mamamayan',
  'Location locked · Geotagged, {place}':
      'Nakuha na ang lokasyon · Naka-geotag, {place}',
  'Finding your location…': 'Hinahanap ang iyong lokasyon…',
  'Photo of the scene. Tap to capture.': 'Litrato ng lugar. I-tap para kumuha.',
  'Tap to capture': 'I-tap para kumuha',
  'YOUR REPORT IS CLOSED': 'SARADO NA ANG ULAT MO',
  'CLOSED': 'SARADO',
  'No emergency found': 'Walang nakitang emergency',
  'Checked {time} — no fire found': 'Sinuri {time} — walang nakitang sunog',
  'Thank you for reporting. If you see fire here again, report it again.':
      'Salamat sa pag-report. Kung may makita ka ulit na sunog dito, i-report ulit.',
  'Asked within 100 m of the fire': 'Tinanong sa loob ng 100 m mula sa sunog',
  'Nearest open shelter': 'Pinakamalapit na bukas na shelter',
  'WAY': 'DAAN',
  'Seen and being checked': 'Nakita na at sinusuri',
  'A crew is on the way': 'May crew na papunta',
  'You will see the truck here when it shares its location.':
      'Makikita mo rito ang trak kapag ibinahagi nito ang lokasyon.',
  'Responders': 'Mga responder',
  'Need more help?': 'Kailangan pa ng tulong?',
  'Add another kind of responder. No new photo needed.':
      'Magdagdag ng ibang uri ng responder. Hindi na kailangan ng bagong litrato.',
  'Choose who to add': 'Piliin kung sino ang idadagdag',
  'Add more help': 'Magdagdag ng tulong',
  'Wrong email or password.': 'Mali ang email o password.',
  'Wrong mobile number or password. Not verified your number yet? Use your email instead.':
      'Mali ang mobile number o password. Hindi pa verified ang number mo? Gamitin muna ang email mo.',
  'RESET PASSWORD': 'I-RESET ANG PASSWORD',
  'Enter your account email and we\'ll send a reset link.':
      'Ilagay ang email ng account mo at magpapadala kami ng reset link.',
  'you@email.com': 'you@email.com',
  'CANCEL': 'KANSELAHIN',
  'SEND LINK': 'IPADALA ANG LINK',
  'WELCOME BACK': 'MALIGAYANG PAGBABALIK',
  'Sign in so responders know who is reporting and where to find you.':
      'Mag-sign in para malaman ng mga responder kung sino ang nagre-report at saan ka hahanapin.',
  'Email address': 'Email address',
  'Mobile number': 'Mobile number',
  'Password': 'Password',
  'Your password': 'Ang password mo',
  'Your RepLiT password': 'Ang password mo sa RepLiT',
  'We sent a link to {email}. Until you open it, {before} stays.':
      'Nagpadala kami ng link sa {email}. Hangga’t hindi mo ito binubuksan, mananatili ang {before}.',
  'Show password': 'Ipakita ang password',
  'Hide password': 'Itago ang password',
  'Use mobile number': 'Gamitin ang mobile number',
  'You sign in with your email. We will email you a link to confirm it.':
      'Email mo ang gamit sa pag-sign in. Magpapadala kami ng link sa email mo para makumpirma ito.',
  'Use email instead': 'Email na lang ang gamitin',
  'Forgot password?': 'Nakalimutan ang password?',
  'Sign in': 'Mag-sign in',
  'Still signing in. This can take up to a minute.':
      'Nagsa-sign in pa. Puwede itong umabot nang isang minuto.',
  'Locked out or offline? Hotlines need no account and no internet.':
      'Hindi maka-sign in o offline? Hindi kailangan ng account o internet sa mga hotline.',
  'New to the app?': 'Bago ka sa app?',
  'Want to be an affiliate?': 'Gusto mo bang maging affiliate?',
  'Register here': 'Magparehistro dito',
  'Want to be an affiliate? Register here':
      'Gusto mong maging affiliate? Magparehistro',
  'Sign in to report an emergency, or to take runs for your agency.':
      'Mag-sign in para mag-report ng emergency, o para tumanggap ng mga run '
      'para sa iyong ahensya.',
  'Could not open the page. Visit {url}.':
      'Hindi mabuksan ang page. Pumunta sa {url}.',
  'Create account': 'Gumawa ng account',
  'A saved report was turned down: {why}':
      'Hindi tinanggap ang isang naka-save na report: {why}',
  'Could not load {layer}.': 'Hindi ma-load ang {layer}.',
  'Location is off. Turn it on to see the nearest first.':
      'Naka-off ang location. I-on ito para mauna ang pinakamalapit.',
  'Location permission is off. Allow it to see the nearest first.':
      'Hindi pinapayagan ang location. Payagan ito para mauna ang pinakamalapit.',
  'Could not find your location yet. Move near a window or outdoors.':
      'Hindi pa makita ang lokasyon mo. Lumapit sa bintana o lumabas.',
  'Still no signal. It keeps trying every 15 seconds.':
      'Wala pa ring signal. Sumusubok ulit ito kada 15 segundo.',
  'The server is not taking it yet. It keeps trying every 15 seconds.':
      'Hindi pa ito tinatanggap ng server. Sumusubok ulit ito kada 15 segundo.',
  'Could not open the dialler. Dial 911 directly.':
      'Hindi mabuksan ang dialer. Tumawag nang direkta sa 911.',
  'NO SIGNAL — QUEUED': 'WALANG SIGNAL — NAKAPILA',
  'NO SIGNAL': 'WALANG SIGNAL',
  'RESPONDERS': 'MGA RESPONDER',
  'LOCATING YOU': 'HINAHANAP KA',
  'NO LOCATION YET': 'WALA PANG LOKASYON',
  'LOCATION OFF': 'NAKA-OFF ANG LOCATION',
  'Tap to try again': 'I-tap para subukan ulit',
  'Tap to turn on': 'I-tap para i-on',
  'Showing where you last were': 'Ipinapakita kung saan ka huling naroon',
  'You\'re here': 'Nandito ka',
  'Showing Metro Manila until a fix arrives':
      'Ipinapakita ang Metro Manila hanggang makuha ang lokasyon mo',
  'Location on': 'Naka-on ang location',
  'GPS accurate to {m} m': 'Tama ang GPS hanggang {m} m',
  '1 REPORT WAITING': '1 REPORT ANG NAGHIHINTAY',
  '{n} REPORTS WAITING': '{n} REPORT ANG NAGHIHINTAY',
  'Retrying every 15 seconds': 'Sumusubok ulit kada 15 segundo',
  'Waiting on the server — retrying every 15 seconds':
      'Hinihintay ang server — sumusubok ulit kada 15 segundo',
  'Try now': 'Subukan ngayon',
  'Call 911': 'Tumawag sa 911',
  'Saved on this phone': 'Naka-save sa phone na ito',
  "What's happening": 'Nangyayari ngayon',
  'Live': 'Live',
  '{distance} away · {ago}': '{distance} · {ago}',
  'Nearest first': 'Pinakamalapit muna',
  'Newest first': 'Pinakabago muna',
  'Checking what is happening…': 'Tinitingnan kung ano ang nangyayari…',
  'Evacuation site open': 'Bukas ang evacuation site',
  'SPACE FOR {n}': 'KASYA ANG {n}',
  '{kind} report': 'Report ng {kind}',
  'Queued at {time}': 'Nakapila mula {time}',
  'QUEUED': 'NAKAPILA',
  'Map layers not saved yet': 'Hindi pa naka-save ang mga layer ng mapa',
  'Map layers cached': 'Naka-save na ang mga layer ng mapa',
  'They save the next time the map has signal':
      'Mase-save ito sa susunod na may signal ang mapa',
  'Downloaded {ago}': 'Na-download {ago}',
  'READY': 'HANDA',
  'All {n} hotlines': 'Lahat ng {n} na hotline',
  'Dial without data': 'Tumawag kahit walang data',
  'Emergency': 'Emergency',
  'Not at the moment': 'Hindi sa ngayon',
  'Risk level': 'Antas ng panganib',
  'Fire hydrant': 'Fire hydrant',
  'Body of water': 'Anyong-tubig',
  'Underground cistern': 'Cistern sa ilalim ng lupa',
  '{area}, {n} reports, {band} confidence':
      '{area}, {n} na report, {band} na katiyakan',
  '1 REPORT': '1 REPORT',
  '{n} REPORTS': '{n} NA REPORT',
  'Earlier': 'Mas maaga',
  'This month': 'Buwang ito',
  'Your reports': 'Ang mga report mo',
  'Sent': 'Naipadala',
  'Active': 'Aktibo',
  'Resolved': 'Naayos na',
  'Nothing sent yet': 'Wala ka pang naipadala',
  'Reports you send appear here.':
      'Lalabas dito ang mga report na ipinadala mo.',
  'Only the responders and barangay staff on the incident see your name and photos.':
      'Ang mga responder at staff ng barangay lang na humahawak sa insidente ang nakakakita ng pangalan at mga litrato mo.',
  'Date unknown': 'Hindi alam ang petsa',
  'Today at {time}': 'Ngayong araw, {time}',
  'Closed — it could not be confirmed': 'Sarado na — hindi ito nakumpirma',
  'Closed — responders checked and found no fire':
      'Sarado na — sinuri ng mga responder at walang nakitang sunog',
  'Joined to a neighbouring incident': 'Isinama sa katabing insidente',
  'Waiting to be grouped with others': 'Naghihintay na maipangkat sa iba',
  'Being checked: the photo and your phone show different places.':
      'Sinusuri: magkaiba ang lugar sa litrato at sa phone mo.',
  'Submitted for review. An admin will award +50% once approved.':
      'Naipadala na para suriin. Makukuha mo ang +50% kapag inaprubahan ng admin.',
  'VERIFY YOUR IDENTITY': 'I-VERIFY ANG PAGKAKAKILANLAN MO',
  'Photograph your PhilID card or ePhilID and its QR code, then take a matching selfie. All three must be taken now with the camera — saved pictures are not accepted. An administrator checks the QR code on PSA\'s PhilSys Check and awards +50%.':
      'Kunan ng litrato ang PhilID card o ePhilID mo at ang QR code nito, saka kumuha ng selfie na kamukha mo. Kailangang kunan ang tatlo ngayon gamit ang camera — hindi tinatanggap ang naka-save na litrato. Susuriin ng isang administrator ang QR code sa PhilSys Check ng PSA at bibigyan ka ng +50%.',
  'National ID': 'National ID',
  'Tap to photograph the side with your picture':
      'I-tap para kunan ang side na may litrato mo',
  'QR code': 'QR code',
  'On the back of the card. Tap to photograph it.':
      'Nasa likod ng card. I-tap para kunan ito.',
  'Selfie': 'Selfie',
  'Tap to take a selfie': 'I-tap para mag-selfie',
  'I agree to an administrator checking my QR code on PSA\'s PhilSys Check. PSA records the date, my first name and the result.':
      'Pumapayag ako na suriin ng isang administrator ang QR code ko sa PhilSys Check ng PSA. Itatala ng PSA ang petsa, ang first name ko at ang resulta.',
  'TAP TO RETAKE': 'I-TAP PARA KUNAN ULIT',
  'Submit for review': 'Ipadala para suriin',
  'Your photos are held in private storage, seen only by the reviewing administrator, and deleted once the review is decided. The +50% applies once it is approved.':
      'Nakatago sa private storage ang mga litrato mo, makikita lang ng administrator na sumusuri, at buburahin kapag tapos na ang pagsusuri. Makukuha ang +50% kapag naaprubahan.',
  'Your answer did not reach RepLiT. Check your signal and try again.':
      'Hindi umabot sa RepLiT ang sagot mo. Tingnan ang signal mo at subukan ulit.',
  'Could not open the dialer for 911.':
      'Hindi mabuksan ang dialer para sa 911.',
  'Someone within {m} metres reported a fire near you.':
      'May nag-report ng sunog malapit sa iyo, sa loob ng {m} metro.',
  'Someone within {m} metres reported a fire near you {ago}.':
      'May nag-report ng sunog malapit sa iyo, sa loob ng {m} metro, {ago}.',
  'Someone within {m} metres reported a fire on {street}.':
      'May nag-report ng sunog sa {street}, sa loob ng {m} metro mula sa iyo.',
  'Someone within {m} metres reported a fire on {street} {ago}.':
      'May nag-report ng sunog sa {street}, sa loob ng {m} metro mula sa iyo, {ago}.',
  'a minute ago': 'isang minuto ang nakalipas',
  '{n} minutes ago': '{n} minuto ang nakalipas',
  'an hour ago': 'isang oras ang nakalipas',
  'You won\'t be asked about this one again.':
      'Hindi ka na tatanungin ulit tungkol dito.',
  'DO YOU SEE IT TOO?': 'NAKIKITA MO RIN BA?',
  'Confirming takes you through the same photo step, so your answer becomes a real report — not just a tap.':
      'Dadaan ang pagkumpirma sa parehong hakbang ng litrato, kaya magiging totoong report ang sagot mo — hindi lang isang tap.',
  'Need help now? Call 911': 'Kailangan ng tulong ngayon? Tumawag sa 911',
  'Yes, I can see it': 'Oo, nakikita ko',
  'Close': 'Isara',
  'Map credits': 'Pinagmulan ng mapa',
  'No, and stop asking about this':
      'Hindi, at huwag na akong tanungin tungkol dito',
  'NEARBY FIRE ALERT': 'ALERTO: MAY SUNOG MALAPIT',
  'Loading the map': 'Nilo-load ang mapa',
  '{distance} FROM YOU': '{distance} MULA SA IYO',
  'Could not load notifications.': 'Hindi ma-load ang mga notification.',
  'There is nothing to open for this one.': 'Walang mabubuksan para dito.',
  'New fire': 'Bagong sunog',
  '1 more new fire': 'May 1 pang bagong sunog',
  '{n} more new fires': 'May {n} pang bagong sunog',
  'Fire alert': 'Alerto sa sunog',
  'Incident update': 'Update sa insidente',
  'Dispatched unit': 'Ipinadalang unit',
  'Routed to your team': 'Ipinasa sa team mo',
  'Alarm request': 'Alarm request',
  'Alarm raised': 'Itinaas ang alarm',
  'BFP answered': 'Sumagot ang BFP',
  'Nothing unread': 'Walang hindi pa nababasa',
  'Alerts': 'Mga alerto',
  'Mark all read': 'Markahang nabasa lahat',
  'No alerts yet': 'Wala pang alerto',
  'Alerts near you appear here.':
      'Lalabas dito ang mga alertong malapit sa iyo.',
  'Could not send a test notification.':
      'Hindi makapagpadala ng test notification.',
  'Notifications': 'Mga notification',
  'EMERGENCY ALERTS': 'MGA EMERGENCY ALERT',
  'Get alerted about incidents reported near you.':
      'Maalerto tungkol sa mga insidenteng iniulat malapit sa iyo.',
  'Send test notification': 'Magpadala ng test notification',
  'When off, this phone gets no notifications. Alerts still appear in the inbox.':
      'Kapag naka-off, walang notification sa phone na ito. Lalabas pa rin ang mga alerto sa inbox.',
  'Step {n} of 6': 'Hakbang {n} sa 6',
  'Skip': 'Laktawan',
  'Hi, I\'m Lit.': 'Hi, ako si Lit.',
  'I\'m a firefly. I\'ll show you how to report an emergency here — about a minute.':
      'Alitaptap ako. Ipapakita ko sa iyo kung paano mag-report ng emergency dito — mga isang minuto lang.',
  'Show me around': 'Ipakita mo sa akin',
  'Skip for now': 'Laktawan muna',
  'Hold SOS for two seconds': 'Pindutin nang dalawang segundo ang SOS',
  'A tap sends nothing. Holding is what starts a report, so it can\'t happen by accident in your pocket.':
      'Walang naipapadala sa isang tap. Ang matagal na pagpindot ang nagsisimula ng report, kaya hindi ito mangyayari nang hindi sinasadya sa bulsa mo.',
  'Next': 'Susunod',
  'Pick who should come, then take one photo':
      'Piliin kung sino ang darating, saka kumuha ng isang litrato',
  'Fire, police, medical, barangay — one or several. The photo is required: it tells the responders what they are driving into.':
      'Sunog, pulis, medikal, barangay — isa o ilan. Kailangan ang litrato: dito makikita ng mga responder kung ano ang dadatnan nila.',
  'One photo of the scene': 'Isang litrato ng lugar',
  'Required — there is no skip': 'Kailangan — hindi puwedeng laktawan',
  'Reports near each other become one':
      'Nagiging isa ang mga report na magkakalapit',
  'If a neighbour reports the same fire, RepLiT groups it with yours into a single Area — so responders see one incident, not five.':
      'Kapag na-report din ng kapitbahay ang parehong sunog, pagsasamahin ito ng RepLiT sa report mo bilang isang Area — kaya isang insidente ang makikita ng mga responder, hindi lima.',
  'Area confidence': 'Katiyakan ng area',
  'Medium': 'Katamtaman',
  'You may be asked to confirm': 'Baka tanungin ka para kumpirmahin',
  'When something is reported within 100 metres of you, RepLiT asks one question. Answering makes the report more certain.':
      'Kapag may na-report sa loob ng 100 metro mula sa iyo, isang tanong ang itatanong ng RepLiT. Kapag sumagot ka, mas tiyak ang report.',
  'Do you see it too?': 'Nakikita mo rin ba?',
  'Fire reported 180 m from you': 'May sunog na na-report 180 m mula sa iyo',
  'Yes, report it': 'Oo, i-report ito',
  'Practice — nothing is sent': 'Practice — walang ipapadala',
  'Practice SOS dial. Hold for two seconds. Nothing is sent.':
      'Practice na SOS. Pindutin nang dalawang segundo. Walang ipapadala.',
  'That\'s it. Nothing was sent — this was practice.':
      'Iyon na iyon. Walang naipadala — practice lang ito.',
  'Keep your finger down until the ring closes.':
      'Huwag iangat ang daliri hanggang magsara ang bilog.',
  'I\'ve got it': 'Nakuha ko na',
  'Skip practice': 'Laktawan ang practice',
  'You\'re ready': 'Handa ka na',
  'Verify your account when you have time':
      'I-verify ang account mo kapag may oras ka',
  'It makes your reports count for more. You never need it to report.':
      'Mas bibigyang-halaga ang mga report mo. Hindi mo ito kailangan para makapag-report.',
  'Open the map': 'Buksan ang mapa',
  'Your number is verified.': 'Verified na ang number mo.',
  'Verify your number': 'I-verify ang number mo',
  'Enter the code we sent to {to}.':
      'Ilagay ang code na ipinadala namin sa {to}.',
  'your phone': 'phone mo',
  "We'll text you a 6-digit code. You do this only once.":
      'Ite-text namin sa iyo ang 6-digit na code. Isang beses lang ito.',
  "We'll text you a 6-digit code. It adds 40% to your trust level.":
      'Ite-text namin sa iyo ang 6-digit na code. Dagdag ito na 40% sa trust level mo.',
  'Verify code': 'I-verify ang code',
  'Send code': 'Ipadala ang code',
  'Send again in {s} s': 'Ipadala ulit sa loob ng {s} s',
  'Send the code again': 'Ipadala ulit ang code',
  'Use a different number': 'Gumamit ng ibang number',
  'We use your number to check you are a real person and to contact you about your reports. Never share this code: we never ask for it.':
      'Ginagamit namin ang number mo para masigurong totoong tao ka at para makontak ka tungkol sa mga report mo. Huwag ibigay ang code na ito: hindi namin ito hihingin.',
  'RepLiT user': 'RepLiT user',
  'Fire alerts with the app closed': 'Mga alerto sa sunog kahit sarado ang app',
  'RepLiT tells you about a fire within 100 m of where you are now. To know that while the app is closed, it needs your location "All the time". It sends it to RepLiT about every 15 minutes, and only for these alerts.':
      'Sinasabihan ka ng RepLiT tungkol sa sunog sa loob ng 100 m mula sa kinaroroonan mo ngayon. Para malaman iyon kahit sarado ang app, kailangan nito ang location mo nang "Palagi" ("All the time"). Ipinapadala ito sa RepLiT mga bawat 15 minuto, at para lang sa mga alertong ito.',
  'Not now': 'Hindi muna',
  'Allow': 'Payagan',
  'ABOUT REPLIT': 'TUNGKOL SA REPLIT',
  'RepLiT is the emergency reporting network for Metro Manila.':
      'Ang RepLiT ang emergency reporting network ng Metro Manila.',
  'In a real emergency, hold SOS or call 911.':
      'Sa totoong emergency, pindutin nang matagal ang SOS o tumawag sa 911.',
  'Account': 'Account',
  'Your profile': 'Ang profile mo',
  'Account details': 'Detalye ng account',
  'Edit': 'I-edit',
  'Settings': 'Settings',
  'Barangay alerts': 'Mga alerto ng barangay',
  'Fires within 100 m, and your reports':
      'Mga sunog sa loob ng 100 m, at ang mga report mo',
  'On. Fires within 100 m reach you even when RepLiT is closed.':
      'Naka-on. Aabot sa iyo ang mga sunog sa loob ng 100 m kahit sarado ang RepLiT.',
  'Allow location "All the time" so fires within 100 m reach you when RepLiT is closed.':
      'Payagan ang location nang "Palagi" ("All the time") para umabot sa iyo ang mga sunog sa loob ng 100 m kahit sarado ang RepLiT.',
  'Light mode': 'Light mode',
  'The pale ground, for daylight': 'Maliwanag na kulay, para sa araw',
  'Your alerts come in the same language':
      'Sa parehong wika darating ang mga alerto mo',
  'Send a test alert': 'Magpadala ng test alert',
  'Check this phone receives them':
      'Tingnan kung natatanggap ito ng phone na ito',
  'More': 'Iba pa',
  'What you sent, and where it got to':
      'Ang mga ipinadala mo, at kung saan na umabot',
  'Alerts and updates sent to you': 'Mga alerto at update na ipinadala sa iyo',
  'Help center': 'Help center',
  'How reporting works': 'Paano mag-report',
  'About RepLiT': 'Tungkol sa RepLiT',
  'Emergency reporting for Metro Manila':
      'Emergency reporting para sa Metro Manila',
  'Check for updates': 'Tingnan kung may update',
  // WHAT'S NEXT, 1.1: the banner when a newer release is out.
  "There's a new update!": 'May bagong update!',
  'RepLiT {version} is ready to install.':
      'Handa nang i-install ang RepLiT {version}.',
  'UPDATE': 'I-UPDATE',
  'RepLiT {version} is out. Install it with Sideloadly, as before.':
      'Labas na ang RepLiT {version}. I-install ito sa Sideloadly, gaya ng dati.',
  // WHAT'S NEXT, 1.2: Change password, for residents and staff.
  'Change password': 'Palitan ang password',
  'Signs you out of your other phones': 'Masa-sign out ka sa iba mong phone',
  'This signs you out on your other phones and browsers.':
      'Masa-sign out ka sa iba mong phone at browser.',
  'Current password': 'Kasalukuyang password',
  'New password': 'Bagong password',
  'New password again': 'Bagong password ulit',
  'Show passwords': 'Ipakita ang mga password',
  'Enter your current password.': 'Ilagay ang kasalukuyang password mo.',
  'Use 8 to 128 characters for the new password.':
      'Gumamit ng 8 hanggang 128 na character para sa bagong password.',
  'The two new passwords are not the same.':
      'Hindi magkapareho ang dalawang bagong password.',
  'The new password is the same as the current one.':
      'Pareho ang bagong password sa kasalukuyan.',
  'That is not your current password.':
      'Hindi iyan ang kasalukuyang password mo.',
  'The password could not be changed. Try again.':
      'Hindi mapalitan ang password. Subukan ulit.',
  'Password changed. Your other phones and browsers are signed out.':
      'Napalitan na ang password. Na-sign out na ang iba mong phone at browser.',
  // The 6 November list: staff sign in at @replit.com, and their password
  // links go to their own email.
  "Enter your email and we'll send a reset link. Staff: your personal email.":
      'Ilagay ang email mo para sa reset link. Staff: ang personal email mo.',
  'Enter an email like name@gmail.com.':
      'Maglagay ng email na tulad ng name@gmail.com.',
  'Use their own email: @replit.com addresses have no mailbox.':
      'Gamitin ang sarili nilang email: walang mailbox ang mga @replit.com na address.',
  'Use your own email: @replit.com addresses have no mailbox.':
      'Gamitin ang sarili mong email: walang mailbox ang mga @replit.com na address.',
  'Their personal email': 'Ang personal email nila',
  'We email them a link to set their password. Reset links go there too.':
      'Padadalhan namin sila ng link para itakda ang password nila. Doon din ipapadala ang mga reset link.',
  'Account ready': 'Handa na ang account',
  '{name} signs in with this address.':
      'Ito ang address na gagamitin ni {name} sa pag-sign in.',
  'Sign-in address': 'Address sa pag-sign in',
  // Resident sign-up (7 November): first and last name, the mobile
  // number optional.
  'Last name': 'Apelyido',
  'Please enter your first name.': 'Ilagay ang pangalan mo.',
  'Please enter your last name.': 'Ilagay ang apelyido mo.',
  'Mobile number (optional)': 'Mobile number (opsyonal)',
  'Checking it by SMS is coming soon.':
      'Malapit nang masuri ito sa pamamagitan ng SMS.',
  'That email is already confirmed.': 'Kumpirmado na ang email na iyan.',
  'We sent a link to {email}. Open it to confirm.':
      'Nagpadala kami ng link sa {email}. Buksan ito para kumpirmahin.',
  'The email could not be saved. Try again.':
      'Hindi ma-save ang email. Subukan ulit.',
  'Personal email': 'Personal email',
  'PERSONAL EMAIL': 'PERSONAL EMAIL',
  'Add one, so a forgotten password can be reset':
      'Magdagdag nito, para ma-reset ang password kapag nakalimutan',
  '{email} · confirmed': '{email} · kumpirmado',
  '{email} · open the link we sent':
      '{email} · buksan ang link na ipinadala namin',
  'If you forget your password, the reset link comes to this email.':
      'Kapag nakalimutan mo ang password mo, sa email na ito ipapadala ang reset link.',
  'Get the newest version of RepLiT':
      'Kunin ang pinakabagong bersiyon ng RepLiT',
  'Version {v} installed': 'Naka-install ang bersiyon {v}',
  'Log out': 'Mag-log out',
  'REPLIT · METRO MANILA': 'REPLIT · METRO MANILA',
  'Your National ID is being checked': 'Sinusuri pa ang National ID mo',
  'Its 50% applies once an administrator approves it':
      'Makukuha ang 50% nito kapag inaprubahan ng isang administrator',
  'Add your National ID for +50%': 'Idagdag ang National ID mo para sa +50%',
  'Responders weigh verified reports more heavily':
      'Mas pinahahalagahan ng mga responder ang mga verified na report',
  'Confirm your email for +10%': 'Kumpirmahin ang email mo para sa +10%',
  'One tap on a link we send you': 'Isang tap lang sa link na ipapadala namin',
  'Add your mobile number for +40%':
      'Idagdag ang mobile number mo para sa +40%',
  'Confirmed with a code by SMS': 'Kinukumpirma gamit ang code sa SMS',
  'Email': 'Email',
  'Mobile': 'Mobile',
  'Not added yet': 'Wala pa',
  'Please enter your full name.': 'Ilagay ang buong pangalan mo.',
  'Enter your mobile number, like 0917 123 4567.':
      'Ilagay ang mobile number mo, gaya ng 0917 123 4567.',
  'Please enter a valid email address.': 'Maglagay ng tamang email address.',
  'Password must be at least 8 characters.':
      'Dapat hindi bababa sa 8 character ang password.',
  'Please agree to sharing your location and reports.':
      'Pumayag muna sa pagbabahagi ng location at mga report mo.',
  'Could not reach the server. Check the API URL in api_config.dart.':
      'Hindi ma-contact ang server. Tingnan ang API URL sa api_config.dart.',
  'CREATE YOUR ACCOUNT': 'GUMAWA NG ACCOUNT MO',
  "We'll text a code to this number. You sign in with it from then on.":
      'Magte-text kami ng code sa number na ito. Ito na ang gagamitin mo sa pag-sign in.',
  'Full name': 'Buong pangalan',
  'As on your ID': 'Gaya ng sa ID',
  'At least 8 characters': 'Hindi bababa sa 8 character',
  'Your trust level, up to 100%': 'Ang trust level mo, hanggang 100%',
  'Build your credibility score': 'Palakasin ang iyong credibility score',
  'Number': 'Numero',
  'Your number and ID can wait.': 'Puwedeng mamaya na ang numero at ID.',
  'I agree that my location and reports may be shared with responders and their agencies during an emergency.':
      'Pumapayag ako na maibahagi ang location at mga report ko sa mga responder at sa kanilang ahensiya habang may emergency.',
  'You have a report open until the fire is out.':
      'May bukas kang report hanggang mapatay ang sunog.',
  // v2.0.17: the exact place, and what helps when there is none.
  'Move the map until the pin is on the fire.':
      'Igalaw ang mapa hanggang nasa sunog ang pin.',
  'Your phone does not say where you are. Move the map until the pin is on the fire.':
      'Hindi masabi ng phone mo kung nasaan ka. Igalaw ang mapa hanggang nasa sunog ang pin.',
  'Your phone only knows it to about {distance}. Move the map until the pin is on the fire.':
      'Hanggang mga {distance} lang ang alam ng phone mo. Igalaw ang mapa hanggang nasa sunog ang pin.',
  'Not sent yet. Set the place on the map first.':
      'Hindi pa naipadala. Ilagay muna ang lugar sa mapa.',
  'Set on map': 'Ilagay sa mapa',
  'Change': 'Palitan',
  'Set on the map · {place}': 'Inilagay sa mapa · {place}',
  'Location may be {distance} off': 'Puwedeng mali nang {distance}',
  'You can set the place on the map next.':
      'Puwede mong ilagay ang lugar sa mapa sa susunod.',
  'Place set on the map by hand': 'Mano-manong inilagay ang lugar sa mapa',
  'Place may be {distance} off':
      'Puwedeng {distance} ang layo ng tunay na lugar',
  'Written {when}, sent later': 'Isinulat {when}, mas huling naipadala',
  'written {when}': 'isinulat {when}',
  'Where they set it on the map': 'Kung saan nila inilagay sa mapa',
  'The phone had no signal when it was written.':
      'Walang signal ang phone noong isinulat ito.',
  'The phone gave only an approximate location. The photo or what they wrote may show the place.':
      'Tantiyang lokasyon lang ang ibinigay ng phone. Baka makita ang lugar sa litrato o sa isinulat nila.',
  'Approximate location — tap to fix':
      'Tantiyang lokasyon lang — i-tap para ayusin',
  '{problem} Tap for settings.': '{problem} I-tap para sa settings.',
  'Open settings': 'Buksan ang settings',
  'RepLiT covers Metro Manila only. Call 911 for help where you are.':
      'Metro Manila lang ang sakop ng RepLiT. Tumawag sa 911 para sa tulong kung nasaan ka.',
  // v2.0.17: a saved report that waited for more than an hour.
  'Is it still burning?': 'Nasusunog pa rin ba?',
  'Your report from {when} could not be sent.':
      'Hindi naipadala ang report mo ({when}).',
  'Yes, send it': 'Oo, ipadala',
  'No, delete it': 'Hindi, burahin',
  'Written {when}': 'Isinulat {when}',
  'Saved on this phone. Keep RepLiT open until it is sent.':
      'Naka-save sa phone na ito. Huwag isara ang RepLiT hanggang maipadala.',
  'Saved on this phone. It sends itself when the signal is back.':
      'Naka-save sa phone na ito. Kusa itong ipapadala pagbalik ng signal.',
  'Grouped with reports within 50 m': 'Isinama sa mga report sa loob ng 50 m',
  'Within 50 m of an active incident':
      'Nasa loob ng 50 m ng isang aktibong insidente',
  'A new incident — the first report here':
      'Bagong insidente — ang unang report dito',
  'Report done': 'Tapos na ang report',
  'Report closed': 'Sarado na ang report',
  'Report sent': 'Naipadala ang report',
  'Confirming': 'Kinukumpirma',
  'FIRE OUT': 'PATAY NA ANG SUNOG',
  'NOT CONFIRMED': 'HINDI NAKUMPIRMA',
  'GETTING YOU HELP': 'IKINUKUHA KA NG TULONG',
  'Responders put the fire out. Thank you for reporting.':
      'Napatay na ng mga responder ang sunog. Salamat sa pag-report.',
  'A coordinator could not confirm it. Still happening? Report again or call a hotline.':
      'Hindi ito nakumpirma ng coordinator. Nangyayari pa ba? Mag-report ulit o tumawag sa hotline.',
  'Responders found no fire. Still see one? Report it again.':
      'Walang nakitang sunog ang mga responder. May nakikita ka pa? I-report ulit.',
  'This screen follows your report until the fire is out.':
      'Sinusundan ng screen na ito ang report mo hanggang mapatay ang sunog.',
  'Report received': 'Natanggap ang report',
  'Photo and GPS stored': 'Naka-save ang litrato at GPS',
  'Responders notified': 'Naabisuhan ang mga responder',
  // v2.0.17: whether a station heard of the report.
  'Notifying responders': 'Inaabisuhan ang mga responder',
  'The fire stations are being alerted': 'Inaalerto na ang mga fire station',
  'The fire stations are being alerted. Stay somewhere safe.':
      'Inaalerto na ang mga fire station. Manatili sa ligtas na lugar.',
  'Once a station has it': 'Kapag nakuha na ng isang station',
  'No answer': 'Walang sagot',
  'NO ANSWER YET': 'WALA PANG SUMASAGOT',
  'No answer yet': 'Wala pang sumasagot',
  'No fire station has answered your report. Call 911 too.':
      'Wala pang fire station na sumagot sa report mo. Tumawag din sa 911.',
  'Call 911 too': 'Tumawag din sa 911',
  'CALL 911 NOW': 'TUMAWAG NA SA 911',
  'Call 911 now': 'Tumawag na sa 911',
  'No station could be reached': 'Walang naabot na station',
  'RepLiT could not reach a fire station.':
      'Walang naabot na fire station ang RepLiT.',
  'A station sees it once it opens RepLiT':
      'Makikita ito ng station kapag binuksan ang RepLiT',
  'Your report': 'Report mo',
  'No connection since {time}.': 'Walang koneksyon mula {time}.',
  'No connection since {time}': 'Walang koneksyon mula {time}',
  'New incidents cannot reach you.':
      'Hindi ka maaabot ng mga bagong insidente.',
  'This page is from then.': 'Mula pa noon ang page na ito.',
  'Neighbours within 100 m were alerted too':
      'Inalerto rin ang mga kapitbahay sa loob ng 100 m',
  'Waiting to be accepted': 'Naghihintay na tanggapin',
  'Closed by a coordinator': 'Isinara ng isang coordinator',
  'Responders reached the scene': 'Nakarating na sa lugar ang mga responder',
  'Responders are on the way': 'Papunta na ang mga responder',
  'A responding organization is checking it':
      'Sinusuri na ito ng isang organisasyon',
  'Open it from Your reports to follow it':
      'Buksan ito sa Ang mga report mo para masundan',
  'Your report is done': 'Tapos na ang report mo',
  'Responders are working on it': 'Inaasikaso na ito ng mga responder',
  'Once responders are on scene': 'Kapag nasa lugar na ang mga responder',
  'Track it live': 'Sundan nang live',
  'New update': 'Bagong update',
  'Something else? Call a hotline': 'May iba pa? Tumawag sa hotline',
  'Retry': 'Subukan ulit',
  'Sign in again': 'Mag-sign in ulit',
  'Could not load your account.': 'Hindi ma-load ang account mo.',
  'Admin accounts sign in on the web console, not in the app: {url}':
      'Sa web console nagsa-sign in ang mga admin account, hindi sa app: {url}',
  'Still connecting. This can take up to a minute.':
      'Kumokonekta pa. Puwede itong umabot nang isang minuto.',
  'Could not pinpoint your location. Move near a window or outdoors and try again.':
      'Hindi matukoy ang lokasyon mo. Lumapit sa bintana o lumabas, saka subukan ulit.',
  'Could not submit the report. Check your connection.':
      'Hindi naipadala ang report. Tingnan ang connection mo.',
  'Could not submit the report or save it. Check your connection.':
      'Hindi naipadala o na-save ang report. Tingnan ang connection mo.',
  'WHAT ARE WE SENDING?': 'ANO ANG IPAPADALA NATIN?',
  'Who should respond': 'Sino ang dapat tumugon',
  'Photo of the scene': 'Litrato ng lugar',
  'Required': 'Kailangan',
  'Anything else': 'May iba pa',
  'Optional — what responders should know':
      'Opsiyonal — ano ang dapat malaman ng mga responder',
  'Finding your location. Your report sends right after.':
      'Hinahanap ang lokasyon mo. Ipapadala agad ang report mo pagkatapos.',
  'Choose who to call': 'Piliin kung sino ang tatawagan',
  'Send report': 'Ipadala ang report',
  'LOCATION LOCKED': 'NAKUHA NA ANG LOKASYON',
  'FINDING YOUR LOCATION': 'HINAHANAP ANG LOKASYON MO',
  '{agency}, always included': '{agency}, laging kasama',
  'Fire is always included. Add any other help you need.':
      'Laging kasama ang Sunog. Idagdag ang iba pang tulong na kailangan mo.',
  'Pinpointing your location…': 'Hinahanap ang eksaktong lokasyon mo…',
  'Geotagged, {place}': 'May geotag, {place}',
  'Photo of the scene. Tap to take it again.':
      'Litrato ng lugar. I-tap para kunan ulit.',
  'Retake': 'Kunan ulit',
  'Connecting to RepLiT': 'Kumokonekta sa RepLiT',
  'EMERGENCY RESPONSE NETWORK': 'NETWORK PARA SA EMERGENCY',
  'VERIFY YOUR ACCOUNT': 'I-VERIFY ANG ACCOUNT MO',
  'It tells responders how far to trust your reports. You can report without it.':
      'Sinasabi nito sa mga responder kung gaano mapagkakatiwalaan ang mga report mo. Makakapag-report ka kahit wala ito.',
  'Channels': 'Mga paraan',
  'Badges': 'Mga badge',
  'Under 50': 'Mababa sa 50',
  '50 to 89': '50–89',
  '90 to 99': '90–99',
  "Documents are held privately, used only to confirm who you are, and deleted after review. An admin checks a National ID on PSA's PhilSys Check.":
      'Pribadong itinatago ang mga dokumento, ginagamit lang para kumpirmahin kung sino ka, at binubura pagkatapos suriin. Sinusuri ng admin ang National ID sa PhilSys Check ng PSA.',
  'Verified': 'Verified',
  'Coming soon': 'Malapit na',
  'Confirm it with a code by SMS': 'Kumpirmahin gamit ang code sa SMS',
  'Submitted — an administrator is checking it':
      'Naipadala na — sinusuri ito ng isang administrator',
  'Not accepted — take the photos again':
      'Hindi tinanggap — kunan ulit ang mga litrato',
  'Camera only — ID, QR code and selfie must be live':
      'Camera lang — dapat live ang ID, QR code at selfie',
  'Link sent — open it on this phone':
      'Naipadala na ang link — buksan ito sa phone na ito',
  'Tap for a confirmation link': 'I-tap para sa confirmation link',
  '{channel}, plus {n} percent. {line}':
      '{channel}, dagdag na {n} porsiyento. {line}',
  'CONFIRM YOUR EMAIL': 'KUMPIRMAHIN ANG EMAIL MO',
  'Send the link': 'Ipadala ang link',
  // Sign-up's email link (7 November), in place of a texted code.
  'CHECK YOUR EMAIL': 'TINGNAN ANG EMAIL MO',
  'EMAIL CONFIRMED': 'KUMPIRMADO NA ANG EMAIL',
  'your email': 'ang email mo',
  "We'll email a link to {email}. Open it to confirm.":
      'Magpapadala kami ng link sa {email}. Buksan ito para makumpirma.',
  'Sending a link to {email}…': 'Nagpapadala ng link sa {email}…',
  'We sent a link to {email}. Open it in Gmail and tap Verify my email. It works for 24 hours.':
      'Nagpadala kami ng link sa {email}. Buksan ito sa Gmail at i-tap ang Verify my email. Gumagana ito nang 24 oras.',
  'We sent a link to {email}. Open the email and tap Verify my email. It works for 24 hours.':
      'Nagpadala kami ng link sa {email}. Buksan ang email at i-tap ang Verify my email. Gumagana ito nang 24 oras.',
  '{email} is confirmed.': 'Kumpirmado na ang {email}.',
  'Open Gmail': 'Buksan ang Gmail',
  'Open your email': 'Buksan ang email mo',
  'Not in your inbox? Look in Spam or Promotions.':
      'Wala sa inbox mo? Tingnan sa Spam o Promotions.',
  'Send the link again': 'Ipadala ulit ang link',
  // Burner email addresses (backend v1.12.23).
  "Temporary email addresses can't be used. Use your own, like Gmail.":
      'Hindi puwede ang pansamantalang email. Gamitin ang sarili mong email, gaya ng Gmail.',
  "Your email is from a temporary email service, so it can't be confirmed.":
      'Galing sa pansamantalang email service ang email mo, kaya hindi ito makukumpirma.',
  'No more links today. Use the newest email, or ask again tomorrow.':
      'Wala nang link ngayong araw. Gamitin ang pinakabagong email, o humingi ulit bukas.',
  'Could not send the email. Check your connection.':
      'Hindi maipadala ang email. Tingnan ang koneksyon mo.',
  'Open your email app and look for the email from RepLiT.':
      'Buksan ang email app mo at hanapin ang email mula sa RepLiT.',
  'Developer options are on': 'Naka-on ang Developer options',
  'USB debugging is on too.': 'Naka-on din ang USB debugging.',
  "They let other apps fake your location. Turn them off in your phone's Settings, then open RepLiT again.":
      'Dahil dito, puwedeng gawing peke ng ibang app ang lokasyon mo. I-off ang mga ito sa Settings ng phone mo, saka buksan ulit ang RepLiT.',
  'Exit': 'Lumabas',
  'In an emergency, call 911': 'Kung may emergency, tumawag sa 911',
  'No connection. Check your internet and try again.':
      'Walang connection. Tingnan ang internet mo at subukan ulit.',
  'The download didn\'t finish. Check your connection and try again.':
      'Hindi natapos ang download. Tingnan ang connection mo at subukan ulit.',
  'The download was damaged on the way. Try again.':
      'Nasira ang download habang dumarating. Subukan ulit.',
  'The newest release can\'t be read. Please tell the RepLiT team.':
      'Hindi mabasa ang pinakabagong release. Pakisabi sa RepLiT team.',
  'This build can\'t install updates. Ask the RepLiT team for the newest one.':
      'Hindi makapag-install ng update ang build na ito. Hingin sa RepLiT team ang pinakabago.',
  'Android couldn\'t open the installer. Try again in a little while.':
      'Hindi mabuksan ng Android ang installer. Subukan ulit maya-maya.',
  'You already have the newest version.':
      'Nasa iyo na ang pinakabagong bersiyon.',
  'Couldn\'t check for updates. Try again in a little while.':
      'Hindi makatingin ng update. Subukan ulit maya-maya.',
  'CHECK FOR UPDATES': 'TINGNAN KUNG MAY UPDATE',
  'Installed: version {v}': 'Naka-install: bersiyon {v}',
  'Looking for a newer version…': 'Naghahanap ng mas bagong bersiyon…',
  'You have the latest version.': 'Nasa iyo na ang pinakabagong bersiyon.',
  'Version {v} is ready.': 'Handa na ang bersiyon {v}.',
  'Download: {size}. Wi-Fi is best.':
      'Laki ng download: {size}. Mas mabuti kung naka-Wi-Fi.',
  'Download and install': 'I-download at i-install',
  'Downloading…': 'Dina-download…',
  'Signing in…': 'Nagsa-sign in…',
  'Sending…': 'Ipinapadala…',
  'Saving…': 'Sine-save…',
  'Creating account…': 'Ginagawa ang account…',
  'Logging out…': 'Nagla-log out…',
  'Deleting…': 'Binubura…',
  'Checking…': 'Tinitingnan…',
  'Loading…': 'Naglo-load…',
  'Downloading… {n}%': 'Dina-download… {n}%',
  'Android asks you to confirm the install and, the first time, to allow installs from RepLiT.':
      'Hihingin ng Android na kumpirmahin mo ang pag-install at, sa unang beses, na payagan ang pag-install mula sa RepLiT.',
  'Downloaded. Finish the install in the window Android opened.':
      'Na-download na. Tapusin ang pag-install sa window na binuksan ng Android.',
  'Version {v} is downloaded and ready to install.':
      'Na-download na ang bersiyon {v} at handa nang i-install.',
  'Install': 'I-install',
  'Opening the installer…': 'Binubuksan ang installer…',
  'Open the installer again': 'Buksan ulit ang installer',
  'SOS — hold to report': 'SOS — pindutin nang matagal para mag-report',
  '{tab}, tab {n} of {of}': '{tab}, tab {n} sa {of}',
  'Hide {what}': 'Itago {what}',
  'Show {what}': 'Ipakita {what}',
  'the incident': 'ang insidente',
  'A quick tour of the map': 'Maikling tour ng mapa',
  'Reports group into Areas': 'Nagsasama-sama ang mga report bilang Area',
  'Three neighbours reporting the same fire show up here as one incident, not three.':
      'Kapag tatlong kapitbahay ang nag-report ng iisang sunog, lalabas ito rito bilang isang insidente, hindi tatlo.',
  'SOS lives here': 'Nandito ang SOS',
  'Hold it for two seconds from any screen. A tap does nothing.':
      'Pindutin ito nang dalawang segundo mula sa kahit anong screen. Walang mangyayari sa isang tap.',
  'Got it': 'Sige',
  'Map tilt {n} degrees. Tap for {next} degrees':
      'Nakatagilid ang mapa nang {n} degrees. I-tap para gawing {next} degrees',
  'Map tilt unavailable on the flat map':
      'Hindi puwedeng itagilid ang patag na mapa',
  'ENTER THE CODE': 'ILAGAY ANG CODE',
  'Sending a code to {phone}…': 'Nagpapadala ng code sa {phone}…',
  'We sent a 6-digit code to {phone}. It works for 5 minutes.':
      'Nagpadala kami ng 6-digit na code sa {phone}. Gumagana ito nang 5 minuto.',
  'Verify': 'I-verify',
  'Later': 'Mamaya na',
  'Report photo': 'Litrato ng report',
  'Loading the photo': 'Nilo-load ang litrato',
  'The photo could not be loaded.': 'Hindi ma-load ang litrato.',
  'Close photo': 'Isara ang litrato',
  'Pinch or double-tap to zoom': 'I-pinch o i-double tap para mag-zoom',
  'Point the map north': 'Iharap sa hilaga ang mapa',
  'Show where I am': 'Ipakita kung nasaan ako',
  'Turn the map with me': 'Iikot ang mapa kasabay ko',
  'Stop turning the map': 'Itigil ang pag-ikot ng mapa',
  'FIRE PREVENTION': 'PAG-IWAS SA SUNOG',
  'HEALTH': 'KALUSUGAN',
  'Prevent Common Fire Hazards': 'Iwasan ang Karaniwang Sanhi ng Sunog',
  'Inspect wiring, unplug idle appliances, and keep flammables away from heat sources.':
      'Suriin ang wiring, bunutin sa saksakan ang mga appliance na hindi ginagamit, at ilayo sa init ang mga bagay na madaling magliyab.',
  'Most home fires start from everyday hazards that are easy to control.':
      'Karamihan sa sunog sa bahay ay nagsisimula sa mga pang-araw-araw na panganib na madaling kontrolin.',
  'Electrical safety': 'Kaligtasan sa kuryente',
  'Inspect cords for fraying, cracks, or exposed wires and replace damaged ones.':
      'Tingnan kung may punit, bitak, o lantad na wire ang mga kordon at palitan ang mga sira.',
  'Avoid overloading outlets and extension cords (\'octopus\' connections).':
      'Huwag pagsabay-sabayin ang maraming saksak sa isang outlet o extension cord (\'octopus\' na koneksiyon).',
  'Unplug irons, chargers, and appliances when they are not in use.':
      'Bunutin sa saksakan ang plantsa, charger, at mga appliance kapag hindi ginagamit.',
  'Have a licensed electrician check old or faulty wiring.':
      'Ipasuri sa lisensiyadong electrician ang luma o sirang wiring.',
  'In the kitchen': 'Sa kusina',
  'Never leave cooking unattended, especially when frying.':
      'Huwag iwanan ang niluluto, lalo na kapag nagpiprito.',
  'Keep curtains, paper, and plastic well away from the stove.':
      'Ilayo nang husto sa kalan ang kurtina, papel, at plastik.',
  'Close the LPG tank valve after cooking and check hoses for leaks.':
      'Isara ang valve ng tangke ng LPG pagkatapos magluto at tingnan kung may tagas ang hose.',
  'Open flame and smoking': 'Apoy at paninigarilyo',
  'Keep candles, matches, and lighters out of reach of children.':
      'Ilayo sa abot ng mga bata ang kandila, posporo, at lighter.',
  'Put out cigarettes completely and never smoke in bed.':
      'Patayin nang tuluyan ang sigarilyo at huwag manigarilyo sa kama.',
  'Store gasoline and flammable liquids outside, in sealed containers.':
      'Itago sa labas ng bahay ang gasolina at mga likidong madaling magliyab, sa saradong lalagyan.',
  'Smoke Alarm Maintenance': 'Pag-aalaga sa Smoke Alarm',
  'Test alarms monthly, replace batteries yearly, and swap units every 10 years.':
      'Subukan ang alarm buwan-buwan, palitan ang baterya taon-taon, at palitan ang unit kada 10 taon.',
  'A working smoke alarm gives you the early warning you need to escape.':
      'Ang gumaganang smoke alarm ang maagang babala na kailangan mo para makatakas.',
  'Where to place them': 'Saan ilalagay',
  'Install alarms inside each bedroom and on every level of the home.':
      'Maglagay ng alarm sa bawat kuwarto at sa bawat palapag ng bahay.',
  'Mount on the ceiling or high on a wall, away from vents and windows.':
      'Ikabit sa kisame o mataas sa dingding, malayo sa bentilasyon at bintana.',
  'Monthly and yearly': 'Buwan-buwan at taon-taon',
  'Press the test button every month to confirm it sounds.':
      'Pindutin ang test button buwan-buwan para masigurong tumutunog ito.',
  'Replace the battery at least once a year, or as soon as it chirps.':
      'Palitan ang baterya kahit isang beses sa isang taon, o agad kapag nag-beep na ito.',
  'Clear dust away with a vacuum or a soft brush.':
      'Alisin ang alikabok gamit ang vacuum o malambot na brush.',
  'When to replace': 'Kailan papalitan',
  'Replace the entire unit every 10 years.':
      'Palitan ang buong unit kada 10 taon.',
  'Never disable an alarm for nuisance cooking smoke — relocate it instead.':
      'Huwag patayin ang alarm dahil tumutunog ito sa usok ng niluluto — ilipat na lang ito ng puwesto.',
  'Build an Escape Plan': 'Gumawa ng Plano sa Pagtakas',
  'Map two exits per room, agree on a meet point, and practice with your household.':
      'Alamin ang dalawang labasan sa bawat kuwarto, magkasundo sa isang tagpuan, at magpraktis kasama ang pamilya.',
  'In a real fire you may have less than two minutes to get out.':
      'Sa totoong sunog, baka wala pang dalawang minuto ang meron ka para makalabas.',
  'Map your exits': 'Alamin ang mga labasan',
  'Identify two ways out of every room — usually a door and a window.':
      'Alamin ang dalawang daan palabas sa bawat kuwarto — kadalasan isang pinto at isang bintana.',
  'Make sure windows and security grills open quickly from the inside.':
      'Siguraduhing mabilis mabuksan mula sa loob ang mga bintana at grills.',
  'Agree on a meeting point': 'Magkasundo sa isang tagpuan',
  'Pick a safe spot outside, like a specific post, tree, or neighbor\'s gate.':
      'Pumili ng ligtas na lugar sa labas, gaya ng isang poste, puno, o gate ng kapitbahay.',
  'Account for everyone there, and never go back inside for belongings.':
      'Doon bilangin kung kumpleto ang lahat, at huwag nang bumalik sa loob para sa mga gamit.',
  'Practice it': 'Praktisin ito',
  'Walk through the plan with your whole household, including children.':
      'Daanan ang plano kasama ang buong pamilya, pati ang mga bata.',
  'Practice once during the day and once at night.':
      'Magpraktis nang isang beses sa araw at isang beses sa gabi.',
  'Teach everyone the emergency hotline and how to trigger an SOS here.':
      'Ituro sa lahat ang emergency hotline at kung paano mag-SOS dito.',
  'If There\'s Smoke: Stay Low': 'Kapag May Usok: Yumuko',
  'Crawl beneath the smoke layer, cover your mouth, and feel doors before opening.':
      'Gumapang sa ilalim ng usok, takpan ang bibig, at kapain ang pinto bago buksan.',
  'Smoke and toxic gas, not flames, cause most fire deaths. The air near the floor is cleaner.':
      'Usok at nakalalasong gas, hindi apoy, ang sanhi ng karamihan ng namamatay sa sunog. Mas malinis ang hangin malapit sa sahig.',
  'Move low and fast': 'Kumilos nang nakayuko at mabilis',
  'Crawl on your hands and knees, below the smoke layer.':
      'Gumapang gamit ang kamay at tuhod, sa ilalim ng usok.',
  'Cover your nose and mouth with a cloth, ideally a damp one.':
      'Takpan ang ilong at bibig ng tela, mas mabuti kung basa.',
  'Check before you open': 'Suriin bago buksan',
  'Feel doors with the back of your hand before opening them.':
      'Kapain ang pinto gamit ang likod ng kamay bago ito buksan.',
  'If a door is hot, use your second exit instead.':
      'Kung mainit ang pinto, gamitin na lang ang pangalawang labasan.',
  'Once you\'re out': 'Kapag nakalabas ka na',
  'Stay out and go straight to your meeting point.':
      'Huwag nang bumalik at dumiretso sa tagpuan.',
  'Call for help and report the location; do not re-enter.':
      'Tumawag ng tulong at sabihin ang lokasyon; huwag nang pumasok ulit.',
  'Treating Minor Burns': 'Paggamot sa Maliit na Paso',
  'Cool the burn under running water, cover it loosely, and avoid home remedies.':
      'Palamigin ang paso sa umaagos na tubig, takpan nang maluwag, at iwasan ang mga gamot-gamot sa bahay.',
  'Quick, correct first aid limits the damage from minor burns.':
      'Ang mabilis at tamang first aid ay nakababawas sa pinsala ng maliit na paso.',
  'Cool the burn': 'Palamigin ang paso',
  'Hold the area under cool (not ice-cold) running water for 10–20 minutes.':
      'Itapat ang paso sa malamig (hindi nagyeyelong) umaagos na tubig nang 10–20 minuto.',
  'Remove rings or tight items near the burn before it swells.':
      'Tanggalin ang singsing o masisikip na gamit malapit sa paso bago ito mamaga.',
  'Protect it': 'Protektahan ito',
  'Cover loosely with a clean, non-stick cloth or sterile gauze.':
      'Takpan nang maluwag gamit ang malinis na telang hindi dumidikit o sterile na gasa.',
  'Do not apply toothpaste, butter, or ice — these worsen the injury.':
      'Huwag lagyan ng toothpaste, butter, o yelo — lalo nitong pinalalala ang sugat.',
  'When to seek help': 'Kailan hihingi ng tulong',
  'Get medical care for burns larger than your palm, or on the face, hands, or genitals.':
      'Magpatingin sa doktor kung mas malaki sa palad mo ang paso, o kung nasa mukha, kamay, o maselang bahagi ng katawan.',
  'Seek help for blistering, charred or white skin, or any burn on a child.':
      'Humingi ng tulong kung may paltos, sunog o pumuting balat, o kung bata ang napaso.',
  'Smoke Inhalation First Aid': 'First Aid sa Nakalanghap ng Usok',
  'Get to fresh air, watch for trouble breathing, and call for help on warning signs.':
      'Pumunta sa sariwang hangin, bantayan kung nahihirapang huminga, at tumawag ng tulong kapag may babalang palatandaan.',
  'Breathing in smoke can harm someone even without visible burns.':
      'Puwedeng mapinsala ng nalanghap na usok ang isang tao kahit walang nakikitang paso.',
  'Get to fresh air': 'Pumunta sa sariwang hangin',
  'Move the person to fresh air immediately, keeping yourself safe.':
      'Dalhin agad sa sariwang hangin ang tao, nang hindi inilalagay sa panganib ang sarili.',
  'Loosen tight clothing around the neck and chest.':
      'Luwagan ang masisikip na damit sa leeg at dibdib.',
  'Watch for danger signs': 'Bantayan ang mga palatandaan ng panganib',
  'Coughing, hoarseness, soot around the nose or mouth, or trouble breathing.':
      'Pag-ubo, pamamaos, uling sa paligid ng ilong o bibig, o hirap sa paghinga.',
  'Confusion, dizziness, or bluish lips — call emergency services at once.':
      'Pagkalito, pagkahilo, o nangangasul na labi — tumawag agad sa emergency.',
  'While waiting for help': 'Habang naghihintay ng tulong',
  'Keep them calm and sitting upright to ease breathing.':
      'Panatilihin silang kalmado at nakaupo nang tuwid para gumaan ang paghinga.',
  'If you are trained and they stop breathing, begin CPR.':
      'Kung marunong ka at huminto sila sa paghinga, simulan ang CPR.',
  'Helping Someone in Shock': 'Pagtulong sa Taong Nasa Shock',
  'Lay them down, keep them warm, and get medical help — do not give food or drink.':
      'Pahigain sila, panatilihing mainit, at humingi ng tulong medikal — huwag silang bigyan ng pagkain o inumin.',
  'Shock can follow any serious injury or fright.':
      'Puwedeng mangyari ang shock pagkatapos ng malubhang pinsala o matinding takot.',
  'Recognize it': 'Kilalanin ito',
  'Pale, cold, clammy skin; rapid breathing; weakness or confusion.':
      'Maputla, malamig, at malagkit na balat; mabilis na paghinga; panghihina o pagkalito.',
  'What to do': 'Ano ang gagawin',
  'Lay them down and raise their legs slightly if no injury prevents it.':
      'Pahigain sila at itaas nang kaunti ang mga binti kung walang pinsalang pumipigil dito.',
  'Keep them warm with a blanket and reassure them.':
      'Panatilihin silang mainit gamit ang kumot at palakasin ang loob nila.',
  'Do not give food or drink; call for medical help.':
      'Huwag silang bigyan ng pagkain o inumin; tumawag ng tulong medikal.',
  'Stop Bleeding from a Wound': 'Pigilan ang Pagdurugo ng Sugat',
  'Press firmly with a clean cloth, keep pressure on, and call for serious bleeding.':
      'Diinan gamit ang malinis na tela, huwag tigilan ang pagdiin, at tumawag ng tulong kung malala ang pagdurugo.',
  'Controlling heavy bleeding fast can save a life before responders arrive.':
      'Ang mabilis na pagpigil sa malakas na pagdurugo ay puwedeng makapagligtas ng buhay bago dumating ang mga responder.',
  'Apply pressure': 'Diinan',
  'Press firmly on the wound with a clean cloth or a gloved hand.':
      'Diinan nang mabuti ang sugat gamit ang malinis na tela o kamay na may guwantes.',
  'Keep steady pressure; do not lift it to check too often.':
      'Tuloy-tuloy na diinan; huwag madalas iangat para silipin.',
  'Keep it up': 'Ituloy lang',
  'Add more cloth on top if blood soaks through — don\'t remove the first layer.':
      'Patungan ng isa pang tela kapag tumagos ang dugo — huwag tanggalin ang unang tela.',
  'Raise the injured limb above heart level if possible.':
      'Itaas ang nasugatang braso o binti nang mas mataas sa puso kung kaya.',
  'Get help': 'Humingi ng tulong',
  'Call emergency services for deep, spurting, or non-stopping bleeding.':
      'Tumawag sa emergency kung malalim, bumubulwak, o hindi tumitigil ang pagdurugo.',
  'Keep the person warm and still until help arrives.':
      'Panatilihing mainit at hindi gumagalaw ang tao hanggang dumating ang tulong.',
  'All': 'Lahat',
  'Pasay': 'Pasay',
  'National emergency': 'Pambansang emergency',
  'Fire, medical or police — anywhere': 'Sunog, medikal o pulis — kahit saan',
  'For any emergency: police, fire or medical.':
      'Para sa anumang emergency: pulis, bumbero o medikal.',
  'Bureau of Fire · NCR': 'Bureau of Fire · NCR',
  'Direct line to the fire bureau': 'Direktang linya sa fire bureau',
  "BFP's direct line for Metro Manila. It can be faster than 911 for a fire.":
      'Direktang linya ng BFP sa Metro Manila. Puwedeng mas mabilis ito kaysa 911 para sa sunog.',
  'Philippine National Police': 'Philippine National Police',
  'Crimes in progress, public safety':
      'Krimeng nangyayari, kaligtasan ng publiko',
  'For crimes in progress and police help, from the nearest unit.':
      'Para sa krimeng nangyayari at tulong ng pulis, mula sa pinakamalapit na unit.',
  'City rescue and disaster response':
      'Rescue at pagtugon sa sakuna ng lungsod',
  // v1.12.71: each Metro Manila city's own lines, under "My city".
  'City fire station': 'Istasyon ng bumbero ng lungsod',
  'City police station': 'Istasyon ng pulis ng lungsod',
  'City fire district': 'Fire district ng lungsod',
  'City emergency hotline': 'Emergency hotline ng lungsod',
  'City disaster office · ask for local 1017':
      'Disaster office ng lungsod · hanapin ang local 1017',
  'Choose city': 'Pumili ng lungsod',
  'Change city': 'Palitan ang lungsod',
  'YOUR CITY': 'ANG LUNGSOD MO',
  'My city shows its own rescue, fire and police lines.':
      'Ipinapakita ng Lungsod ko ang sariling linya nito ng rescue, bumbero at pulis.',
  'No verified lines yet': 'Wala pang na-verify na linya',
  '1 line': '1 linya',
  '{n} lines': '{n} na linya',
  'Choose your city to see its own lines. 911 works anywhere.':
      'Pumili ng lungsod para makita ang sarili nitong mga linya. Gumagana ang 911 kahit saan.',
  'No verified lines for {city} yet. 911 works anywhere.':
      'Wala pang na-verify na linya para sa {city}. Gumagana ang 911 kahit saan.',
  'From the city government website, checked December 2026.':
      'Mula sa website ng pamahalaang lungsod, sinuri noong Disyembre 2026.',
  'Philippine Red Cross': 'Philippine Red Cross',
  'Ambulance, blood, disaster response':
      'Ambulansiya, dugo, pagtugon sa sakuna',
  'Ambulance, blood services and disaster response.':
      'Ambulansiya, serbisyo sa dugo at pagtugon sa sakuna.',
  'MMDA': 'MMDA',
  'Road crashes, flooding, clearing':
      'Banggaan sa kalsada, baha, paglilinis ng daan',
  'Road accidents, clearing and flood help across Metro Manila.':
      'Aksidente sa kalsada, paglilinis ng daan at tulong sa baha sa buong Metro Manila.',
  'Philippine Coast Guard': 'Philippine Coast Guard',
  'Sea rescue, Manila Bay incidents':
      'Rescue sa dagat, insidente sa Manila Bay',
  'Emergencies at sea, ferry accidents, and coastal search and rescue.':
      'Emergency sa dagat, aksidente ng barko, at search and rescue sa baybayin.',
  'NDRRMC': 'NDRRMC',
  'National disaster operations center':
      'Pambansang sentro ng operasyon sa sakuna',
  'Typhoons, floods, earthquakes and other large emergencies.':
      'Bagyo, baha, lindol at iba pang malalaking emergency.',
  'How do I report an emergency?': 'Paano ako magre-report ng emergency?',
  'Hold the SOS button for 2 seconds, take a photo, choose the help you need, then tap SEND REPORT.':
      'Pindutin nang 2 segundo ang SOS, kumuha ng litrato, piliin ang tulong na kailangan mo, saka i-tap ang IPADALA ANG REPORT.',
  'What happens after I report?':
      'Ano ang mangyayari pagkatapos kong mag-report?',
  'Responders check it and go. Tap TRACK IT LIVE to follow them.':
      'Susuriin ito ng mga responder at pupunta sila. I-tap ang SUNDAN NANG LIVE para sundan sila.',
  'Can I add more responders later?':
      'Puwede ba akong magdagdag ng responder mamaya?',
  "Yes. On the live tracking screen, choose them under 'Need more help?' and tap ADD MORE HELP.":
      "Oo. Sa live tracking screen, piliin sila sa ilalim ng 'Kailangan pa ng tulong?' at i-tap ang MAGDAGDAG NG TULONG.",
  'What is my Trust Level?': 'Ano ang Trust Level ko?',
  'How far responders can trust your reports. Raise it in Profile: email (+10%), phone (+40%) and National ID (+50%).':
      'Kung gaano mapagkakatiwalaan ng mga responder ang mga report mo. Itaas ito sa Profile: email (+10%), phone (+40%) at National ID (+50%).',
  'What are the \'fire near you\' alerts?':
      'Ano ang mga alertong \'may sunog malapit sa iyo\'?',
  'When someone reports a fire within 100 m of you, RepLiT asks if you see it too. Turn these alerts on or off in Profile.':
      'Kapag may nag-report ng sunog sa loob ng 100 m mula sa iyo, tatanungin ka ng RepLiT kung nakikita mo rin ito. I-on o i-off ang mga alertong ito sa Profile.',
  'How do I find a safe area?': 'Paano ako makakahanap ng ligtas na lugar?',
  'Tap a shelter on the map for directions to it.':
      'I-tap ang isang shelter sa mapa para sa direksiyon papunta roon.',
  'What do the colors on the map mean?':
      'Ano ang ibig sabihin ng mga kulay sa mapa?',
  'Turn on Risk zones to see the fire risk: red is high, orange is medium, '
          'yellow is low. RepLiT estimates it from how crowded a barangay is '
          'and how far the nearest fire station is. Fire can start anywhere.':
      'I-on ang Mga mapanganib na lugar para makita ang panganib sa sunog: '
      'pula ang mataas, kahel ang katamtaman, dilaw ang mababa. Tantiya ito '
      'ng RepLiT batay sa dami ng nakatira sa barangay at sa layo ng '
      'pinakamalapit na fire station. Puwedeng magkasunog kahit saan.',
  'Why do you need my camera and location?':
      'Bakit kailangan ninyo ang camera at location ko?',
  'They show responders the fire is real and where it is. Your photos are stored privately.':
      'Ipinapakita nila sa mga responder na totoo ang sunog at kung nasaan ito. Pribadong nakatago ang mga litrato mo.',
  'One photo goes with every report': 'May isang litrato ang bawat report',
  'Answer when a report lands near you':
      'Sumagot kapag may report malapit sa iyo',
  'Photo of your ID': 'Litrato ng ID mo',
  'Step 1 of 3': 'Hakbang 1 sa 3',
  'Fit the whole card inside the frame. Avoid glare.':
      'Ipasok ang buong card sa loob ng frame. Iwasan ang silaw.',
  'Photo of your QR': 'Litrato ng QR mo',
  'Fit the whole QR code inside the frame. It is on the back of the card.':
      'Ipasok ang buong QR code sa loob ng frame. Nasa likod ito ng card.',
  'Live selfie': 'Live na selfie',
  'Step 3 of 3': 'Hakbang 3 sa 3',
  'Look straight at the camera. Remove glasses or a cap if you can.':
      'Tumingin nang diretso sa camera. Tanggalin ang salamin o sumbrero kung kaya.',
  'Fire Department': 'Bumbero',
  'Police Department': 'Pulisya',
  'Medical Support': 'Tulong medikal',
  'Barangay Personnel': 'Tauhan ng barangay',
  'Map': 'Mapa',
  'Hotlines': 'Hotlines',
  'Guides': 'Gabay',
  'Profile': 'Profile',
  'Incident': 'Insidente',
  'Hydrant': 'Hydrant',
  'Fire station': 'Fire station',
  'Police station': 'Police station',
  'Hospital': 'Ospital',
  'Water': 'Tubig',
  'Cistern': 'Cistern',
  'Shelter': 'Shelter',
  'Shelter, no roof': 'Shelter, walang bubong',
  'No roof': 'Walang bubong',
  'Roof': 'Bubong',
  'Risk zone': 'Mapanganib na lugar',
  'Unit': 'Unit',
  'January': 'Enero',
  'February': 'Pebrero',
  'March': 'Marso',
  'April': 'Abril',
  'May': 'Mayo',
  'June': 'Hunyo',
  'July': 'Hulyo',
  'August': 'Agosto',
  'September': 'Setyembre',
  'October': 'Oktubre',
  'November': 'Nobyembre',
  'December': 'Disyembre',
  'Release': 'Bitawan',
  '{distance} away': '{distance} ang layo',
  'SHELTER': 'SHELTER',
  'Open': 'Buksan',
  'Yes': 'Oo',
  'No': 'Hindi',
  'City': 'Lungsod',
  'Address': 'Address',
  'Capacity': 'Kapasidad',
  '{n} people': '{n} tao',
  'Distance': 'Layo',
  'Contact': 'Contact',
  'Notes': 'Notes',
  'Type': 'Uri',
  'Access': 'Daanan',
  'Accessible': 'Madadaanan',
  'Restricted': 'May limitasyon',
  'Accepted': 'Tinanggap na',
  'Now': 'Ngayon',
  'LIVE': 'LIVE',
  'Report': 'Report',
  'DETAILS': 'DETALYE',
  'TRACK': 'SUNDAN',
  'Add': 'Idagdag',
  'Incidents': 'Mga insidente',
  'Shelters': 'Mga shelter',
  'Risk zones': 'Mga mapanganib na lugar',
  'Cisterns': 'Mga cistern',
  'FIRE HYDRANT': 'FIRE HYDRANT',
  'RISK AREA': 'MAPANGANIB NA LUGAR',
  'BODY OF WATER': 'ANYONG-TUBIG',
  'UNDERGROUND CISTERN': 'CISTERN SA ILALIM NG LUPA',
  'FIRE STATION': 'FIRE STATION',
  'POLICE STATION': 'POLICE STATION',
  'HOSPITAL': 'OSPITAL',

  // WHAT'S NEXT, 1.3: the coordinator and responder screens, and the
  // older staff screens behind the menu. Staff terms stay in English as
  // the crews say them: Area, Coordinator, Responder, BFP, fire out, the
  // fire codes and the alarm levels.
  'Could not load the alarm requests. Check your signal.':
      'Hindi ma-load ang mga alarm request. Tingnan ang signal mo.',
  'Set {alarmWord}?': 'Itakda sa {alarmWord}?',
  '{areaName} · now at {alarmWord}': '{areaName} · nasa {alarmWord} ngayon',
  'Every organization on {areaName} sees the new level at once.':
      'Makikita agad ng bawat organisasyon sa {areaName} ang bagong antas.',
  'Set {alarmWord}': 'Itakda sa {alarmWord}',
  'Cancel': 'Kanselahin',
  '{areaName} is now at {alarmWord}.': 'Nasa {alarmWord} na ang {areaName}.',
  'Declined. {askedBy} is told.': 'Tinanggihan. Sasabihan si {askedBy}.',
  'Could not send that. Check your signal.':
      'Hindi naipadala iyan. Tingnan ang signal mo.',
  'Could not open the incident. Check your signal.':
      'Hindi mabuksan ang insidente. Tingnan ang signal mo.',
  'Alarm requests': 'Mga alarm request',
  'Only BFP sets the alarm level.':
      'BFP lang ang nagtatakda ng antas ng alarma.',
  'Waiting': 'Naghihintay',
  'Answered': 'Nasagot',
  'Requests unavailable': 'Hindi available ang mga request',
  'Nothing answered yet': 'Wala pang nasagot',
  'Nothing waiting': 'Walang naghihintay',
  'Requests move here once BFP sets the level or declines, or the coordinator takes one back.':
      'Lumilipat dito ang mga request kapag itinakda ng BFP ang antas o tumanggi ito, o binawi ng coordinator.',
  'A request lands here, with the fire alert, when a Fire Volunteer coordinator asks BFP to raise a fire\'s alarm.':
      'Dumarating dito ang request, kasama ang fire alert, kapag hiniling ng isang Fire Volunteer coordinator sa BFP na itaas ang alarma ng isang sunog.',
  '{word} · now at {alarmWord}': '{word} · nasa {alarmWord} ngayon',
  'Asked by {who}': 'Hiniling ni {who}',
  '{areaName} is already at {alarmWord}. Decline this one instead.':
      'Nasa {alarmWord} na ang {areaName}. Tanggihan na lang ito.',
  'Decline': 'Tanggihan',
  'Open {areaName}': 'Buksan ang {areaName}',
  ' by {answeredBy}': ' ni {answeredBy}',
  'Set{by}{when}.{notes}': 'Itinakda{by}{when}.{notes}',
  'Declined{by}{when}.{notes}': 'Tinanggihan{by}{when}.{notes}',
  'Taken back{when}.{notes}': 'Binawi{when}.{notes}',
  '{areaName} · {alarmWord} asked': '{areaName} · hiniling ang {alarmWord}',
  'Decline this request?': 'Tanggihan ang request na ito?',
  '{areaName} stays at {alarmWord}. {askedBy} is told, with your reason.':
      'Mananatili sa {alarmWord} ang {areaName}. Sasabihan si {askedBy}, kasama ang dahilan mo.',
  'Reason (optional)': 'Dahilan (opsyonal)',
  'Contained at 1st alarm': 'Napigilan sa 1st alarm',
  'Keep it waiting': 'Hayaang naghihintay',
  'Could not load {label}.': 'Hindi ma-load ang {label}.',
  'Dashboard': 'Dashboard',
  'Active Incidents': 'Mga aktibong insidente',
  'In progress now': 'Kasalukuyang nangyayari',
  'Units Deployed': 'Mga unit na naka-deploy',
  'On the way or on site': 'Papunta o nasa lugar na',
  'Alarm Requests': 'Mga alarm request',
  '{_pendingAlarms} pending • review & execute':
      '{_pendingAlarms} naghihintay • suriin at isagawa',
  'No pending requests': 'Walang naghihintay na request',
  'Live Map': 'Live map',
  'Real-time incidents across Metro Manila':
      'Mga insidente ngayon sa buong Metro Manila',
  'Updating live': 'Live na nag-a-update',
  '{value} reports • {value2} responding':
      '{value} report • {value2} rumeresponde',
  'Alarm: {alarm}': 'Alarma: {alarm}',
  'Open incident': 'Buksan ang insidente',
  'Could not load this incident. Check your signal.':
      'Hindi ma-load ang insidenteng ito. Tingnan ang signal mo.',
  'You are responding. Your location is shared while you go.':
      'Rumeresponde ka. Ibinabahagi ang lokasyon mo habang papunta ka.',
  'Accepted.': 'Tinanggap.',
  'Could not accept. Check your connection.':
      'Hindi matanggap. Tingnan ang connection mo.',
  '{name} rejected.': 'Tinanggihan ang {name}.',
  'Could not reject. Check your connection.':
      'Hindi matanggihan. Tingnan ang connection mo.',
  'Area': 'Area',
  '1 report': '1 report',
  '{bandWord} confidence': '{bandWord} na katiyakan',
  'The summary and the post-incident reports are for the teams that responded.':
      'Para sa mga team na rumesponde ang summary at ang mga post-incident report.',
  'Reports': 'Mga report',
  '{n} · photos are staff-only': '{n} · para sa staff lang ang mga litrato',
  '{name} was merged': 'Pinagsama ang {name}',
  '{name} was rejected': 'Tinanggihan ang {name}',
  'Its reports joined a neighbouring incident.':
      'Napunta sa katabing insidente ang mga report nito.',
  'Reason: {value}.': 'Dahilan: {value}.',
  'none given': 'walang ibinigay',
  'Citizen · {pct}% verified': 'Mamamayan · {pct}% verified',
  'asked {asked}': 'hiningan ang {asked}',
  'Accept': 'Tanggapin',
  'Reject this area': 'Tanggihan ang Area na ito',
  'I am going': 'Papunta na ako',
  'Open live': 'Buksan ang live',
  'Accept {name}?': 'Tanggapin ang {name}?',
  // What accepting does (COO-05).
  'This acknowledges it for {team}.': 'Maa-acknowledge ito para sa {team}.',
  'your organization': 'organisasyon mo',
  'Go to {name}?': 'Pumunta sa {name}?',
  'It is verified already. Going shares your location until you arrive.':
      'Verified na ito. Kapag pumunta ka, ibabahagi ang lokasyon mo hanggang makarating ka.',
  'I am going too': 'Pupunta rin ako',
  'Dispatch a unit with this Accept':
      'Mag-dispatch ng unit kasabay ng pagtanggap na ito',
  'Last used first': 'Huling ginamit, una',
  'No unit is available. You can still go.':
      'Walang available na unit. Puwede ka pa ring pumunta.',
  '{u} · last used': '{u} · huling ginamit',
  'Accept and go': 'Tanggapin at pumunta',
  'by 1 person': 'ng 1 tao',
  'by {people} people': 'ng {people} tao',
  '{name}, reported {value}{who}. {bandWord} confidence.':
      '{name}, na-report {value}{who}. {bandWord} na katiyakan.',
  'A rejected incident leaves the live feed for everyone and cannot be reopened.':
      'Mawawala sa live feed para sa lahat ang tinanggihang insidente, at hindi na ito mabubuksan ulit.',
  "Confirm · can't be undone": 'Kumpirmahin · hindi na maibabalik',
  'Reject {name}?': 'Tanggihan ang {name}?',
  'Only Fire Volunteer and BFP coordinators can reject.':
      'Fire Volunteer at BFP coordinator lang ang puwedeng tumanggi.',
  'Why': 'Bakit',
  'Hold to reject': 'I-hold para tanggihan',
  'Hold for 1 second': 'I-hold nang 1 segundo',
  'Keep it': 'Huwag tanggihan',
  'Could not load the fire codes.': 'Hindi ma-load ang mga fire code.',
  '{code_number} recorded at {clockText}.':
      'Naitala ang {code_number} nang {clockText}.',
  '{code} was not recorded': 'Hindi naitala ang {code}',
  'Check your signal, then press it again.':
      'Tingnan ang signal mo, tapos pindutin ulit.',
  'No live incident': 'Walang live na insidente',
  'Fire codes': 'Mga fire code',
  // What each fire code means, from the server (its fire_codes rows). The
  // codes' names are the radio's own and stay.
  'Responding unit has arrived at the incident.':
      'Nakarating na sa insidente ang rumespondeng unit.',
  'Fire is contained and no longer spreading.':
      'Kontrolado na ang sunog at hindi na kumakalat.',
  'Fire has been extinguished.': 'Naapula na ang sunog.',
  'Checking for and extinguishing hidden/residual fire.':
      'Hinahanap at inaapula ang nakatago o natitirang apoy.',
  'Unit is returning to base.': 'Pabalik na sa base ang unit.',
  'Additional water source/tanker required.':
      'Kailangan ng dagdag na mapagkukunan ng tubig o tanker.',
  'Request for more responding units.':
      'Humihiling ng dagdag na rumerespondeng unit.',
  'Possible injured person(s) at the scene.':
      'Posibleng may nasugatan sa lugar.',
  "Pressing a code records it on this incident. It does not change the incident's status.":
      'Kapag pinindot ang isang code, itatala ito sa insidenteng ito. Hindi nito binabago ang status ng insidente.',
  'Codes unavailable': 'Hindi available ang mga code',
  'Fire Volunteer and BFP Coordinators press the fire codes.':
      'Ang mga Fire Volunteer at BFP Coordinator ang pumipindot ng mga fire code.',
  'Codes are pressed on a live incident. When an incident is under way, LIVE shows it and its codes work here.':
      'Sa live na insidente pinipindot ang mga code. Kapag may insidenteng nagaganap, ipinapakita ito sa LIVE at gumagana rito ang mga code nito.',
  'All codes': 'Lahat ng code',
  '1 code': '1 code',
  '{count} codes': '{count} code',
  'Code': 'Code',
  'Could not load the queue. Check your signal.':
      'Hindi ma-load ang queue. Tingnan ang signal mo.',
  'Live — the incident under way': 'Live — ang nagaganap na insidente',
  'Nothing under way': 'Walang nagaganap',
  'No incident is live': 'Walang live na insidente',
  'Accepted incidents show here.':
      'Lumalabas dito ang mga tinanggap na insidente.',
  'Could not do that. Check your connection.':
      'Hindi iyan magawa. Tingnan ang connection mo.',
  'Marked on scene.': 'Minarkahang nasa lugar.',
  'Mark {name} fire out?': 'Markahan ang {name} na fire out?',
  'Everyone responding': 'Lahat ng rumeresponde',
  'Yes, mark fire out': 'Oo, markahang fire out',
  'Not yet, keep it live': 'Hindi pa, panatilihing live',
  'Could not mark fire out. Check your connection.':
      'Hindi mamarkahang fire out. Tingnan ang connection mo.',
  'Request taken back. BFP no longer sees it.':
      'Binawi ang request. Hindi na ito nakikita ng BFP.',
  'Asked BFP for {alarmWord}.': 'Hiniling sa BFP ang {alarmWord}.',
  'Set by BFP · nothing waiting on you':
      'Itinakda ng BFP · walang naghihintay sa iyo',
  '1 request waiting on you': '1 request ang naghihintay sa iyo',
  '{n} requests waiting on you': '{n} request ang naghihintay sa iyo',
  'Set by BFP': 'Itinakda ng BFP',
  'You asked for {alarmWord} · waiting for BFP':
      'Hiniling mo ang {alarmWord} · hinihintay ang BFP',
  'BFP set {alarmWord}{when}, as you asked':
      'Itinakda ng BFP ang {alarmWord}{when}, gaya ng hiniling mo',
  'BFP declined {alarmWord}{when}{value}':
      'Tinanggihan ng BFP ang {alarmWord}{when}{value}',
  'Set by BFP · ask them to raise it':
      'Itinakda ng BFP · hilingin sa kanilang itaas ito',
  'Responder': 'Responder',
  'accepted {agoText}': 'tinanggap {agoText}',
  'NOBODY GOING YET': 'WALA PANG PUMUPUNTA',
  '1 UNIT RESPONDING': '1 UNIT ANG RUMERESPONDE',
  '{going} UNITS RESPONDING': '{going} UNIT ANG RUMERESPONDE',
  'Alarm level': 'Antas ng alarma',
  'Incident details': 'Mga detalye ng insidente',
  'Where it is, confidence, summary and reports':
      'Kung nasaan ito, katiyakan, summary at mga report',
  'Mark fire out': 'Markahang fire out',
  'Hold for fire out': 'I-hold para sa fire out',
  "Everyone stands down. This can't be undone.":
      'Titigil ang lahat ng rumeresponde. Hindi na ito maibabalik.',
  'Reject this incident': 'Tanggihan ang insidenteng ito',
  'You can follow this incident and get directions to it. Fire Volunteer and BFP teams run the response.':
      'Masusundan mo ang insidenteng ito at makakakuha ka ng direksiyon papunta rito. Mga team ng Fire Volunteer at BFP ang nagpapatakbo ng pagresponde.',
  'The incident is marked on scene': 'Minarkahang nasa lugar ang insidente',
  'Within {_onSceneMetres} m of the fire':
      'Nasa loob ng {_onSceneMetres} m mula sa sunog',
  'No location yet': 'Wala pang lokasyon',
  '{formatDistance} away': '{formatDistance} ang layo',
  'last seen {agoText}': 'huling nakita {agoText}',
  'updates every 5 s': 'nag-a-update kada 5 s',
  '{name} · {crew} crew': '{name} · {crew} crew',
  'On route': 'Papunta',
  'Areas': 'Mga Area',
  'Fire stations': 'Mga fire station',
  'Police stations': 'Mga police station',
  'Hospitals': 'Mga ospital',
  'Monitoring Metro Manila': 'Nagbabantay sa Metro Manila',
  'Monitoring Metro Manila · {value}': 'Nagbabantay sa Metro Manila · {value}',
  '{live} on the ground': '{live} nasa lugar',
  'Live incidents': 'Mga live na insidente',
  '1 running now': '1 ang nagaganap ngayon',
  '{running} running now': '{running} ang nagaganap ngayon',
  'New incidents show here.': 'Lumalabas dito ang mga bagong insidente.',
  '{reports} reports': '{reports} report',
  'An Area': 'Isang Area',
  'Area {d}': 'Area {d}',
  '{area} · Fire out, report filed': '{area} · Fire out, na-file ang report',
  'Merged into {area}': 'Pinagsama sa {area}',
  '{_area} · Merged into {area}': '{_area} · Pinagsama sa {area}',
  'Could not load your decisions.': 'Hindi ma-load ang mga desisyon mo.',
  'My decisions': 'Mga desisyon ko',
  'Decisions unavailable': 'Hindi available ang mga desisyon',
  '{count} shown': '{count} ang ipinapakita',
  'Your accepts, rejects, merges and fire outs show here.':
      'Lumalabas dito ang mga pagtanggap, pagtanggi, pagsasama at fire out mo.',
  'Every decision stays in the audit log. It cannot be edited.':
      'Nananatili sa audit log ang bawat desisyon. Hindi ito mae-edit.',
  '{_name} merged into {_name2}.': 'Pinagsama ang {_name} sa {_name2}.',
  'Kept as two incidents.': 'Pinanatiling dalawang insidente.',
  'Could not decide. Check your signal.':
      'Hindi makapagpasya. Tingnan ang signal mo.',
  'Merge into {a}': 'Isama sa {a}',
  'Keep them separate': 'Panatilihing hiwalay',
  'Overlap': 'Overlap',
  'Overlap · {metres} m apart': 'Overlap · {metres} m ang layo',
  'Merge these incidents?': 'Pagsamahin ang mga ito?',
  '{b} has grown into {a}.': 'Lumaki ang {b} hanggang sa {a}.',
  '{b} has grown to within {metres} m of {a}.':
      'Lumaki ang {b} hanggang {metres} m na lang mula sa {a}.',
  'Merging folds {b} into {a}. It cannot be split again.':
      'Kapag pinagsama, maisasama ang {b} sa {a}. Hindi na ito mapaghihiwalay ulit.',
  'The decision window has closed': 'Sarado na ang oras ng pagpapasya',
  'Decide within {_clock}': 'Magpasya sa loob ng {_clock}',
  'They stay as two incidents.': 'Mananatili silang dalawang insidente.',
  'If nobody decides, they stay as two incidents.':
      'Kung walang magpapasya, mananatili silang dalawang insidente.',
  'Alert volume': 'Lakas ng alerto',
  'How loud the alarm rings in the app. At 0% only the notification shows.':
      'Kung gaano kalakas tumunog ang alarma sa app. Sa 0%, ang notification lang ang lalabas.',
  'Save': 'I-save',
  'Play it': 'Patugtugin',
  'You': 'Ikaw',
  'Coordinator · {value}': 'Coordinator · {value}',
  'You can accept and reject': 'Puwede kang tumanggap at tumanggi',
  'You can accept': 'Puwede kang tumanggap',
  'Any agency can accept. Only Fire Volunteer and BFP can reject.':
      'Puwedeng tumanggap ang kahit anong ahensiya. Fire Volunteer at BFP lang ang puwedeng tumanggi.',
  'You can accept incidents that ask for {asked}. Only Fire Volunteer and BFP can reject.':
      'Matatanggap mo ang mga insidenteng humihingi ng {asked}. Fire Volunteer at BFP lang ang puwedeng tumanggi.',
  'Fire alert sound': 'Tunog ng fire alert',
  'Rings when a new incident asks for {asked}.':
      'Tumutunog kapag may bagong insidenteng humihingi ng {asked}.',
  'In the app only.': 'Sa app lang.',
  'Map rotation': 'Pag-ikot ng mapa',
  'Heading-up while moving, compass when still':
      'Sumusunod sa direksiyon habang gumagalaw, compass kapag nakatigil',
  'Hybrid': 'Hybrid',
  'Every accept, reject, merge and fire out you made':
      'Bawat pagtanggap, pagtanggi, pagsasama at fire out na ginawa mo',
  'Fire Volunteer asks to raise the alarm':
      'Mga hiling ng Fire Volunteer na itaas ang alarma',
  'Every notification sent to you': 'Bawat notification na ipinadala sa iyo',
  'Version {label} installed': 'Naka-install ang version {label}',
  'Coordinator · {responderAgencyLabel}':
      'Coordinator · {responderAgencyLabel}',
  'Accept an incident': 'Tumanggap ng insidente',
  'Acknowledges it for your organization when it asks for your agency':
      'Na-acknowledge ito para sa organisasyon mo kapag humihingi ito ng ahensiya mo',
  'Merge or keep separate': 'Pagsamahin o panatilihing hiwalay',
  // v2.0.2: a Coordinator's Profile, "What you can do" and My decisions
  // (Figma COO-15, COO-15b, COO-16).
  'Create and manage your team’s accounts':
      'Gumawa at mamahala ng mga account ng team mo',
  'Create Responder accounts': 'Gumawa ng mga account ng Responder',
  'For your own organisation only': 'Para lang sa sarili mong organisasyon',
  'Approve affiliates or Coordinator accounts':
      'Mag-apruba ng mga affiliate o account ng Coordinator',
  'Admins, on the web console': 'Mga Admin, sa web console',
  'Reopen a closed, rejected, declined or merged incident':
      'Buksan ulit ang insidenteng sarado, tinanggihan, na-decline o pinagsama',
  'Those states are final': 'Hindi na nababago ang mga status na iyon',
  'Request equipment or backup': 'Humiling ng kagamitan o backup',
  'Once your unit is on scene — your Admin gets it':
      'Kapag nasa lugar na ang unit mo — matatanggap ito ng Admin mo',
  'Set the alarm level': 'Itakda ang antas ng alarma',
  'Acknowledges it — and dispatches your unit if you are going too':
      'Naa-acknowledge ito — at ipinapadala ang unit mo kung pupunta ka rin',
  'Request water, equipment or backup': 'Humiling ng tubig, kagamitan o backup',
  'From the scene, after you pick the fire type — your Admin gets it':
      'Mula sa lugar, pagkatapos mong piliin ang uri ng sunog — matatanggap ito ng Admin mo',
  'From the scene, after you pick the fire type. Escalation goes to BFP, the rest to your Admin.':
      'Mula sa lugar, pagkatapos mong piliin ang uri ng sunog. Sa BFP napupunta ang pagtaas ng alarma, sa Admin mo ang iba.',
  'Check hydrants and cisterns': 'Suriin ang mga hydrant at cistern',
  'Functional or non-functional, on every map at once':
      'Gumagana o hindi gumagana, agad sa lahat ng mapa',
  'BFP only — you can ask for it from the scene':
      'BFP lang — puwede mo itong hilingin mula sa lugar',
  'Edit map layers': 'I-edit ang mga layer ng mapa',
  'Admins only. They approve the water sources you suggest.':
      'Mga Admin lang. Sila ang nag-aapruba sa mga water source na iminumungkahi mo.',
  'It saves once. An Admin adds corrections beside it.':
      'Isang beses lang ito nase-save. Admin ang nagdaragdag ng mga pagtatama sa tabi nito.',
  'Declined on scene': 'Na-decline sa lugar',
  'When two incidents overlap': 'Kapag nag-overlap ang dalawang insidente',
  'Follow an incident on LIVE and the map':
      'Sundan ang isang insidente sa LIVE at sa mapa',
  'Its units and its alarm level':
      'Ang mga unit nito at ang antas ng alarma nito',
  'Route to an incident': 'Kumuha ng ruta papunta sa insidente',
  'Directions, once it has been accepted': 'Direksiyon, kapag natanggap na ito',
  'Reject an incident': 'Tumanggi sa isang insidente',
  'Fire Volunteer and BFP coordinators':
      'Mga Fire Volunteer at BFP coordinator',
  'Respond or mark fire out': 'Rumesponde o markahang fire out',
  'Fire Volunteer and BFP': 'Fire Volunteer at BFP',
  'Press fire codes': 'Pumindot ng mga fire code',
  'File the post-incident report': 'Mag-file ng post-incident report',
  'The responding fire team': 'Ang rumerespondeng fire team',
  'BFP coordinators only': 'Mga BFP coordinator lang',
  'Fire Volunteer and BFP coordinators only':
      'Mga Fire Volunteer at BFP coordinator lang',
  'Your units stand down and stop sharing location':
      'Titigil ang mga unit mo at hindi na magbabahagi ng lokasyon',
  'Recorded as events on the incident':
      'Itinatala bilang mga pangyayari sa insidente',
  'Once per incident for your team, no draft':
      'Isang beses kada insidente para sa team mo, walang draft',
  'From the alarm requests Fire Volunteer sends':
      'Mula sa mga alarm request na ipinapadala ng Fire Volunteer',
  'Ask BFP to raise the alarm': 'Hilingin sa BFP na itaas ang alarma',
  'Edit a filed report': 'Mag-edit ng na-file na report',
  'Queue': 'Queue',
  'To decide': 'Ipapasya',
  'To file': 'Ifa-file',
  'Loading the queue…': 'Nilo-load ang queue…',
  'Nothing waiting right now': 'Walang naghihintay ngayon',
  'New incidents for your agency appear here.':
      'Dito lalabas ang mga bagong insidente para sa ahensiya mo.',
  '1 area': '1 Area',
  '{n} incidents': '{n} insidente',
  'Waiting on you': 'Naghihintay sa iyo',
  'Decide': 'Magpasya',
  'These incidents asked for {_askedWord}. Only Fire Volunteer and BFP coordinators can reject.':
      'Humingi ng {_askedWord} ang mga insidenteng ito. Fire Volunteer at BFP coordinator lang ang puwedeng tumanggi.',
  '{areaName} asks for {alarmWord}': 'Humihingi ang {areaName} ng {alarmWord}',
  '{count} alarm requests waiting': '{count} alarm request ang naghihintay',
  '{who}. Only BFP sets the alarm level.':
      '{who}. BFP lang ang nagtatakda ng antas ng alarma.',
  'Newest: {areaName} asks for {alarmWord} · {who}.':
      'Pinakabago: humihingi ang {areaName} ng {alarmWord} · {who}.',
  'Answer': 'Sagutin',
  'Answer them': 'Sagutin ang mga ito',
  '{a} and {b} overlap': 'Nag-o-overlap ang {a} at {b}',
  '{value}. Merge them or keep them separate.':
      '{value}. Pagsamahin sila o panatilihing hiwalay.',
  'They are close': "Malapit sila sa isa't isa",
  'They are {metres} m apart': "{metres} m ang layo nila sa isa't isa",
  'Review': 'Suriin',
  'Accepted incidents show here until the fire is out.':
      'Lumalabas dito ang mga tinanggap na insidente hanggang mapatay ang sunog.',
  'On the ground': 'Nasa lugar',
  'Accepted, nobody going yet': 'Tinanggap, wala pang pumupunta',
  // v2.0.13: a fire alerts its own city's stations first.
  'In other cities': 'Sa ibang lungsod',
  'In {city}': 'Nasa {city}',
  'In another city': 'Nasa ibang lungsod',
  'They alert you only when more help is needed.':
      'Aalertuhin ka lang ng mga ito kapag kailangan ng dagdag na tulong.',
  'Stations nearer to it were alerted first. You can still go and help.':
      'Unang inalerto ang mga istasyong mas malapit dito. Puwede ka pa ring tumulong.',
  'Only staff see who accepted.':
      'Staff lang ang nakakakita kung sino ang tumanggap.',
  'Accepted {clockText}': 'Tinanggap {clockText}',
  'Arrived {clockText}{value}': 'Dumating {clockText}{value}',
  '1 responding': '1 ang rumeresponde',
  '{going} responding': '{going} ang rumeresponde',
  'Nothing to file': 'Walang ifa-file',
  'Reports your team still has to file show here.':
      'Lumalabas dito ang mga report na ifa-file pa ng team mo.',
  'Reports to file': 'Mga report na ifa-file',
  'File report': 'Mag-file ng report',
  'Fire out {whenText} · {value}': 'Fire out {whenText} · {value}',
  'waiting {hours} h': 'naghihintay nang {hours} h',
  'ready to file': 'handa nang i-file',
  'Area {s}': 'Area {s}',
  'Report {number}': 'Report {number}',
  'Citizen': 'Mamamayan',
  '{pct}% verified{value}': '{pct}% verified{value}',
  'What they sent': 'Ang ipinadala nila',
  'No description': 'Walang paglalarawan',
  'Asked for {asked}': 'Humingi ng {asked}',
  'Where the phone was': 'Kung nasaan ang phone',
  'The photo and the phone disagree':
      'Hindi magkatugma ang litrato at ang phone',
  "The photo's location is far from the phone's. Weigh this report with care.":
      'Malayo ang lokasyon ng litrato sa lokasyon ng phone. Timbangin nang mabuti ang report na ito.',
  "The photo has no location of its own. This one is the phone's.":
      'Walang sariling lokasyon ang litrato. Sa phone galing ang lokasyong ito.',
  'Duty': 'Duty',
  'Loading your incidents…': 'Nilo-load ang mga insidente mo…',
  'Only incidents that asked for {agency} appear here.':
      'Mga insidente lang na humingi ng {agency} ang lalabas dito.',
  'Your run': 'Ang run mo',
  'Open run': 'Buksan ang run',
  'Needs a unit': 'Kailangan ng unit',
  '1 incident': '1 insidente',
  '{count} incidents': '{count} insidente',
  'Metro Manila now': 'Metro Manila ngayon',
  'Location sharing is on': 'Naka-on ang pagbabahagi ng lokasyon',
  'Command sees where you are until the Captain marks fire out.':
      'Nakikita ng command kung nasaan ka hanggang markahan ng Captain na fire out.',
  'Location sharing is off': 'Naka-off ang pagbabahagi ng lokasyon',
  'Starts when you tap I am going. Stops at fire out.':
      'Nagsisimula kapag pinindot mo ang Papunta na ako. Tumitigil sa fire out.',
  'No incident needs {unit}': 'Walang insidenteng nangangailangan ng {unit}',
  'Alerts are off on this phone': 'Naka-off ang mga alerto sa phone na ito',
  'New incidents do not ring here.':
      'Hindi tutunog dito ang mga bagong insidente.',
  'Turn on': 'I-on',
  'This phone cannot get alerts': 'Hindi maabot ng mga alerto ang phone na ito',
  'It rings only while RepLiT is open.':
      'Tumutunog lang ito habang bukas ang RepLiT.',
  'Do not disturb is on': 'Naka-on ang Do not disturb',
  'The sound is off on this phone': 'Naka-off ang tunog ng phone na ito',
  'New incidents arrive without a sound.':
      'Walang tunog ang pagdating ng mga bagong insidente.',
  'Incidents that ask for {agencyLabel} appear here.':
      'Dito lalabas ang mga insidenteng humihingi ng {agencyLabel}.',
  'Incidents that ask for {agencyLabel} arrive here with a sound.':
      'Darating dito nang may tunog ang mga insidenteng humihingi ng {agencyLabel}.',
  'Live now': 'Live ngayon',
  'To verify': 'Ive-verify',
  'Units out': 'Mga unit sa labas',
  'Standby': 'Standby',
  'Place': 'Lugar',
  'Around you': 'Sa paligid mo',
  'Within {aroundMetres} m': 'Sa loob ng {aroundMetres} m',
  'Places near you show here once the phone knows where you are.':
      'Lalabas dito ang mga lugar na malapit sa iyo kapag alam na ng phone kung nasaan ka.',
  'Nothing within {aroundMetres} m. Turn on more layers.':
      'Wala sa loob ng {aroundMetres} m. Mag-on ng iba pang layer.',
  '{formatDistance} from {name}': '{formatDistance} mula sa {name}',
  'Could not reach command. Check your signal.':
      'Hindi maabot ang command. Tingnan ang signal mo.',
  'That did not go through. Check your signal.':
      'Hindi iyon natuloy. Tingnan ang signal mo.',
  'You go as {_unit}. Your location is shared until the Captain marks fire out.':
      'Pupunta ka bilang {_unit}. Ibabahagi ang lokasyon mo hanggang markahan ng Captain na fire out.',
  'Going verifies this incident for every agency.':
      'Kapag pumunta ka, magiging verified ang insidenteng ito para sa bawat ahensiya.',
  'Cancel, go back': 'Kanselahin, bumalik',
  "I can't go": 'Hindi ako makakapunta',
  "Can't go to {name}?": 'Hindi makakapunta sa {name}?',
  'Everyone on this fire sees that you are not coming. If nobody else is going, its stations are alerted again.':
      'Makikita ng lahat sa sunog na ito na hindi ka darating. Kung wala nang ibang papunta, aalertuhin ulit ang mga istasyon nito.',
  'You are no longer going.': 'Hindi ka na papunta.',
  'You are on another fire now': 'Nasa ibang sunog ka ngayon',
  'Going to this one takes you off it.':
      'Kapag pumunta ka rito, aalis ka roon.',
  'A new report came in. Look at it before you reject.':
      'May bagong report. Tingnan muna ito bago mo i-reject.',
  'You are not going to this fire. Tap I am going first.':
      'Hindi ka papunta sa sunog na ito. I-tap muna ang Papunta na ako.',
  'You are at the fire already. Its Coordinator marks it fire out.':
      'Nasa sunog ka na. Ang Coordinator nito ang magmamarka ng fire out.',
  'This fire has not alerted your station. You can follow it, but not do this.':
      'Hindi pa inaalerto ng sunog na ito ang istasyon mo. Masusubaybayan mo ito, pero hindi mo ito magagawa.',
  'One of the two incidents has ended, so they stay separate.':
      'Tapos na ang isa sa dalawang insidente, kaya mananatili silang hiwalay.',
  'Crews are on their way to both incidents, so they stay separate.':
      'May mga crew na papunta sa dalawang insidente, kaya mananatili silang hiwalay.',
  'Too many tries for now. Try again later.':
      'Masyado nang maraming subok sa ngayon. Subukan ulit mamaya.',
  'You are going. Your location is shared while you go.':
      'Papunta ka na. Ibinabahagi ang lokasyon mo habang papunta ka.',
  'Verified.': 'Verified.',
  'Mark arrived?': 'Markahang dumating?',
  'Everyone on this fire sees you on scene. The Captain marks fire out.':
      'Makikita ng lahat ng nasa sunog na ito na nasa lugar ka na. Ang Captain ang magmamarka ng fire out.',
  'Not yet': 'Hindi pa',
  '{label} is unavailable.': 'Hindi available ang {label}.',
  '{label} sent to command.': 'Naipadala sa command ang {label}.',
  'Could not send. Check your signal.':
      'Hindi maipadala. Tingnan ang signal mo.',
  'Could not send the request. Check your signal.':
      'Hindi maipadala ang request. Tingnan ang signal mo.',
  'Could not load the reports. Check your signal.':
      'Hindi ma-load ang mga report. Tingnan ang signal mo.',
  '{count} reports': '{count} report',
  'Photos are for staff only.': 'Para sa staff lang ang mga litrato.',
  'No reports could be read.': 'Walang report na mabasa.',
  'Could not load this incident': 'Hindi ma-load ang insidenteng ito',
  'Check your signal and try again.': 'Tingnan ang signal mo at subukan ulit.',
  '{formatDistance} from you': '{formatDistance} mula sa iyo',
  '1 citizen': '1 mamamayan',
  '{reports} citizens': '{reports} mamamayan',
  'First reported': 'Unang na-report',
  'Agencies asked': 'Mga hiningang ahensiya',
  'Acknowledged by': 'Na-acknowledge ng',
  'Route to the Area': 'Ruta papunta sa Area',
  'Directions only — going is I am going':
      'Direksiyon lang — ang pagpunta ay Papunta na ako',
  '{name} is over': 'Tapos na ang {name}',
  'A coordinator rejected it. Nobody goes.':
      'Tinanggihan ito ng isang coordinator. Walang pupunta.',
  'Its reports joined a neighbouring incident. Go from that one.':
      'Napunta sa katabing insidente ang mga report nito. Doon ka magsimula.',
  'Verify, without going': 'I-verify, nang hindi pumupunta',
  'Back to duty': 'Bumalik sa duty',
  'Rejected': 'Tinanggihan',
  'Stood down': 'Pinatigil',
  'Fire out at {clockText}.': 'Fire out nang {clockText}.',
  'ETA {_etaText}': 'ETA {_etaText}',
  'A coordinator rejected it while you were going. Your location sharing has stopped.':
      'Tinanggihan ito ng isang coordinator habang papunta ka. Tumigil na ang pagbabahagi ng lokasyon mo.',
  'Navigate': 'Mag-navigate',
  'What happened': 'Ang nangyari',
  'Your unit': 'Ang unit mo',
  'Codes to command': 'Mga code sa command',
  'Location sharing stopped': 'Tumigil ang pagbabahagi ng lokasyon',
  'Nothing more is asked of you for this incident.':
      'Wala nang hinihingi sa iyo para sa insidenteng ito.',
  'Your location is not going out': 'Hindi naipapadala ang lokasyon mo',
  'Allow RepLiT to use your location, so command can see you while you are on this run.':
      'Payagan ang RepLiT na gamitin ang lokasyon mo, para makita ka ng command habang nasa run na ito ka.',
  'Your location is still shared': 'Ibinabahagi pa rin ang lokasyon mo',
  'Your location is shared': 'Ibinabahagi ang lokasyon mo',
  'Until the Captain marks fire out.':
      'Hanggang markahan ng Captain na fire out.',
  'Arrived': 'Dumating',
  'Arrived {clockText}': 'Dumating {clockText}',
  'Marked on its own when you reach the fire, or by you':
      'Kusang namamarkahan kapag naabot mo ang sunog, o ikaw ang magmamarka',
  'The incident was marked arrived': 'Minarkahang dumating sa insidente',
  'Fire out {clockText}': 'Fire out {clockText}',
  'The Captain calls it on scene': 'Ang Captain ang nagdedeklara nito sa lugar',
  'Stood down {clockText}': 'Pinatigil {clockText}',
  'Location sharing stops': 'Titigil ang pagbabahagi ng lokasyon',
  'Your location is no longer shared': 'Hindi na ibinabahagi ang lokasyon mo',
  'Post-incident report': 'Post-incident report',
  'The Captain files it for the whole team':
      'Ang Captain ang magfa-file nito para sa buong team',
  'Fire truck': 'Fire truck',
  'Driver {driver}': 'Driver {driver}',
  '1 on it': '1 ang sakay',
  '{count} on it': '{count} ang sakay',
  'Need water': 'Kailangan ng tubig',
  'More water supply to this fire': 'Dagdag na suplay ng tubig sa sunog na ito',
  'FC-6': 'FC-6',
  'Need assistance': 'Kailangan ng tulong',
  'Backup responders to this fire': 'Mga backup na responder sa sunog na ito',
  'FC-7': 'FC-7',
  'Escalate to BFP': 'I-escalate sa BFP',
  'Fire is out': 'Patay na ang sunog',
  'Tell command — the Captain marks it':
      'Sabihan ang command — ang Captain ang magmamarka nito',
  'FC-3': 'FC-3',
  'Responder · {agencyLabel}': 'Responder · {agencyLabel}',
  '{formatDistance} from the fire near {street}':
      '{formatDistance} mula sa sunog malapit sa {street}',
  'Responder — {agencyLabel}': 'Responder — {agencyLabel}',
  'I am going — acknowledges it if it is still Reported':
      'Pupunta ako — naa-acknowledge ito kung Reported pa',
  'Switch routes while driving': 'Lumipat ng ruta habang nagmamaneho',
  'Tap the grey line — no confirmation':
      'I-tap ang abong linya — walang kumpirmasyon',
  'Mark arrived or declined': 'Markahang dumating o tinanggihan',
  'Arrived needs the fire type; declined needs a short report':
      'Kailangan ang uri ng sunog kapag dumating; kailangan ng maikling ulat kapag tinanggihan',
  'Declined needs a short report':
      'Kailangan ng maikling ulat kapag tinanggihan',
  'Request water, equipment, backup or escalation':
      'Humiling ng tubig, kagamitan, backup o pagtaas ng alarma',
  'After the fire type is set — your Admin gets it':
      'Kapag naitakda na ang uri ng sunog — matatanggap ito ng iyong Admin',
  'Create accounts': 'Gumawa ng mga account',
  'Your Coordinator creates Responder accounts':
      'Ang iyong Coordinator ang gumagawa ng mga account ng Responder',
  'Affiliate registration': 'Pagpaparehistro ng affiliate',
  'Register a new organisation — opens in your browser':
      'Magparehistro ng bagong organisasyon — magbubukas sa iyong browser',
  'Sign out': 'Mag-sign out',
  'Go to an incident': 'Pumunta sa isang insidente',
  'I am going — verifies it if it is still Reported':
      'Papunta na ako — ginagawa itong verified kung Reported pa',
  'Verify an incident': 'Mag-verify ng insidente',
  'Without going, while it is still Reported':
      'Nang hindi pumupunta, habang Reported pa ito',
  'Choose your route': 'Piliin ang ruta mo',
  'Up to three, all passable by a truck':
      'Hanggang tatlo, lahat madadaanan ng trak',
  'Or arrive on your own when you reach the fire':
      'O kusang dumating kapag naabot mo ang sunog',
  'Share your position on a run': 'Ibahagi ang posisyon mo sa isang run',
  'Every 5 seconds, from going to fire out':
      'Kada 5 segundo, mula pagpunta hanggang fire out',
  'Call for water or help': 'Humingi ng tubig o tulong',
  'A code to command and every unit': 'Isang code sa command at sa bawat unit',
  'BFP sets the level': 'BFP ang nagtatakda ng antas',
  'Coordinators only': 'Mga coordinator lang',
  'The Captain on scene': 'Ang Captain sa lugar',
  'The Captain files for the whole team':
      'Ang Captain ang nagfa-file para sa buong team',
  'Responder — {agency}, {unit}': 'Responder — {agency}, {unit}',
  'Incident sounds': 'Mga tunog ng insidente',
  'A longer alert when an incident asks for your agency':
      'Mas mahabang alerto kapag may insidenteng humihingi ng ahensiya mo',
  'Voice directions': 'Direksiyon sa boses',
  'Spoken turn-by-turn on runs': 'Sinasabi ang bawat liko habang nasa run',
  'What you can do': 'Ang mga puwede mong gawin',
  'Your actions as a Responder': 'Ang mga gagawin mo bilang Responder',
  'RUN': 'RUN',
  'Run — the fire you are going to': 'Run — ang sunog na pinupuntahan mo',
  'Bureau of Fire': 'Bureau of Fire',
  'Coast Guard': 'Coast Guard',
  'Response team': 'Response team',
  'ROUTED TO YOUR TEAM': 'IPINASA SA TEAM MO',
  'ROUTED TO {responderAgencyLabel}': 'IPINASA SA {responderAgencyLabel}',
  'ROUTED TO {join}': 'IPINASA SA {join}',
  'Admin': 'Admin',
  'Run': 'Run',
  'No run': 'Walang run',
  'Tap I am going on an incident, and your run shows here.':
      'Pindutin ang Papunta na ako sa isang insidente, at lalabas dito ang run mo.',
  'Open duty': 'Buksan ang duty',
  'Could not open the browser to download the PDF.':
      'Hindi mabuksan ang browser para i-download ang PDF.',
  'Could not reach the server. Try again.':
      'Hindi maabot ang server. Subukan ulit.',
  'Download PDF': 'I-download ang PDF',
  'Could not load pending reports. Check your connection.':
      'Hindi ma-load ang mga naghihintay na report. Tingnan ang connection mo.',
  '{mins} min ago': '{mins} min ang nakalipas',
  '{hrs}h {mins}m ago': '{hrs}h {mins}m ang nakalipas',
  '{value}d ago': '{value} araw ang nakalipas',
  'Pending reports': 'Mga naghihintay na report',
  'Each team that responded files one report, for everyone on it who went.':
      'Isang report ang ifa-file ng bawat rumespondeng team, para sa lahat ng miyembrong pumunta.',
  'Nothing owed. Every report is filed.':
      'Walang kulang. Na-file na ang bawat report.',
  'Fire out {_ago}': 'Fire out {_ago}',
  'File': 'I-file',
  'Fire out recorded': 'Naitala ang fire out',
  'File the report now?': 'I-file na ba ang report?',
  'File the report': 'I-file ang report',
  'Fire out. The report waits in the queue, under To file.':
      'Fire out. Naghihintay ang report sa queue, sa Ifa-file.',
  'Day the fire was out': 'Araw na namatay ang sunog',
  'Day of the incident': 'Araw ng insidente',
  'Time the fire was out': 'Oras na namatay ang sunog',
  'Time of the incident': 'Oras ng insidente',
  'That time has not happened yet.': 'Hindi pa dumarating ang oras na iyan.',
  'Truck': 'Trak',
  'Which vehicles went?': 'Aling mga sasakyan ang pumunta?',
  'Pick every unit that went to this fire.':
      'Piliin ang bawat unit na pumunta sa sunog na ito.',
  'Driver': 'Driver',
  'Who drove?': 'Sino ang nagmaneho?',
  'Whoever drove joins the crew too.': 'Kasama rin sa crew ang nag-drive.',
  'Still needed: {join}': 'Kailangan pa: {join}',
  'False alarm': 'False alarm',
  'Pick the units that went': 'Piliin ang mga unit na pumunta',
  'Which vehicles went': 'Aling mga sasakyan ang pumunta',
  'Which vehicle went': 'Aling sasakyan ang pumunta',
  'Pick the driver': 'Piliin ang driver',
  'Crew who went out': 'Crew na lumabas',
  '{count} selected': '{count} ang napili',
  '{name} — Driver': '{name} — Driver',
  'Equipment taken': 'Dinalang kagamitan',
  'Only what left the unit.': 'Ang mga inilabas lang mula sa unit.',
  'Times': 'Mga oras',
  'Tap to set': 'I-tap para itakda',
  'Could not load your team': 'Hindi ma-load ang team mo',
  'No team to pick from': 'Walang team na mapipili',
  'Could not load your team. Check your connection.':
      'Hindi ma-load ang team mo. Tingnan ang connection mo.',
  'Your account is not in an organization yet. Ask the admin to add you to your team.':
      'Wala pa sa isang organisasyon ang account mo. Hilingin sa admin na idagdag ka sa team mo.',
  'Back to queue': 'Bumalik sa queue',
  'Report saved': 'Na-save ang report',
  'Incident closed': 'Sarado na ang insidente',
  'Formal narrative': 'Pormal na salaysay',
  'Summary': 'Summary',
  'Lit': 'Lit',
  'Pending Verify': 'Naghihintay ng verify',
  'Awaiting review': 'Naghihintay ng pagsusuri',
  'On the way to or on site': 'Papunta o nasa lugar na',
  'Units Standby': 'Mga unit na naka-standby',
  'Ready to respond': 'Handang rumesponde',
  'OPEN INCIDENT': 'BUKSAN ANG INSIDENTE',
  'Could not load incidents. Check your connection.':
      'Hindi ma-load ang mga insidente. Tingnan ang connection mo.',
  'No incidents to review right now.': 'Walang insidenteng susuriin ngayon.',
  'No reports in this incident.': 'Walang report sa insidenteng ito.',
  'UNKNOWN REPORTER': 'HINDI KILALANG NAG-REPORT',
  '{label} broadcast to units.': 'Naipadala ang {label} sa mga unit.',
  'Could not broadcast. Check your connection.':
      'Hindi maipadala. Tingnan ang connection mo.',
  'Request alarm escalation': 'Humiling na itaas ang alarma',
  'Every BFP Coordinator gets this at once. Only BFP sets the alarm level.':
      'Matatanggap ito agad ng bawat BFP Coordinator. BFP lang ang nagtatakda ng antas ng alarma.',
  'Goes to BFP · incident attached': 'Mapupunta sa BFP · kalakip ang insidente',
  'New level': 'Bagong antas',
  'Raise the alarm': 'Itaas ang alarma',
  'Sent to BFP for review.': 'Naipadala sa BFP para suriin.',
  'Alarm escalation requested.': 'Naihiling na itaas ang alarma.',
  'Could not request escalation.': 'Hindi maihiling na itaas ang alarma.',
  'Action failed. Check your connection.':
      'Hindi natuloy. Tingnan ang connection mo.',
  'Reject incident': 'Tanggihan ang insidente',
  'Anyone responding will be told to stand down.':
      'Sasabihang tumigil ang sinumang rumeresponde.',
  'Reason (e.g. verified by mistake)':
      'Dahilan (hal. na-verify nang nagkamali)',
  'REJECT': 'TANGGIHAN',
  'Incident rejected. Anyone responding was stood down.':
      'Tinanggihan ang insidente. Pinatigil ang sinumang rumeresponde.',
  "Respond — I'm going": 'Rumesponde — papunta na ako',
  'Fire out?': 'Fire out na?',
  'Mark this incident resolved and stop the response.':
      'Markahang tapos ang insidenteng ito at itigil ang pagresponde.',
  'Could not resolve. Check your connection.':
      'Hindi matapos. Tingnan ang connection mo.',
  'NO LOCATION': 'WALANG LOKASYON',
  'Escalate alarm': 'Itaas ang alarma',
  'Broadcast a fire code to all responding units':
      'Magpadala ng fire code sa lahat ng rumerespondeng unit',
  'Need Water': 'Kailangan ng tubig',
  'Request additional water supply': 'Humingi ng dagdag na suplay ng tubig',
  'Need Assistance': 'Kailangan ng tulong',
  'Request backup responders': 'Humingi ng mga backup na responder',
  'Request alarm escalation to BFP': 'Humiling sa BFP na itaas ang alarma',
  'Locating incident…': 'Hinahanap ang insidente…',
  'Acknowledged by {verifier}': 'Na-acknowledge ni {verifier}',
  'ROUTE TO THE FIRE': 'RUTA PAPUNTA SA SUNOG',
  'ETA': 'ETA',
  'No active units on this incident.':
      'Walang aktibong unit sa insidenteng ito.',
  'Recorded in the Post-Incident Report': 'Nakatala sa Post-Incident Report',
  'Fire Truck': 'Fire truck',
  'Crew · {count}': 'Crew · {count}',
  'File Post-Incident Report': 'Mag-file ng Post-Incident Report',
  'INCIDENT CLOSED': 'SARADO NA ANG INSIDENTE',
  'INCIDENT REJECTED': 'TINANGGIHAN ANG INSIDENTE',
  'INCIDENT RESOLVED': 'TAPOS NA ANG INSIDENTE',
  'Reason (e.g. false report)': 'Dahilan (hal. maling report)',
  'Incident rejected.': 'Tinanggihan ang insidente.',
  'Could not verify. Check your connection.':
      'Hindi ma-verify. Tingnan ang connection mo.',
  'Could not respond. Check your connection.':
      'Hindi makaresponde. Tingnan ang connection mo.',
  'Citizen report': 'Report ng mamamayan',
  'DESCRIPTION': 'PAGLALARAWAN',
  'REPORTED BY': 'NAG-REPORT',
  'REPORTED': 'NA-REPORT',
  'COORDINATES': 'COORDINATES',
  'ADDRESS': 'ADDRESS',
  'VERIFIED BY': 'NAG-VERIFY',
  'NO PHOTO': 'WALANG LITRATO',
  'PHOTO UNAVAILABLE': 'HINDI AVAILABLE ANG LITRATO',
  'Reported fire photo': 'Litrato ng na-report na sunog',
  'The Post-Incident Report is still owed. File it from Pending reports in the menu.':
      'Kulang pa ang Post-Incident Report. I-file ito mula sa Mga naghihintay na report sa menu.',
  'Closed — Post-Incident Report filed.':
      'Sarado na — na-file ang Post-Incident Report.',
  'This incident has been resolved.': 'Tapos na ang insidenteng ito.',
  'Rejected: {_rejectionReason}': 'Tinanggihan: {_rejectionReason}',
  'This incident was rejected.': 'Tinanggihan ang insidenteng ito.',
  'VERIFY': 'I-VERIFY',
  'You are responding. Open the incident from the map.':
      'Rumeresponde ka. Buksan ang insidente mula sa mapa.',
  "RESPOND — I'M GOING": 'RUMESPONDE — PAPUNTA NA AKO',
  'No actions available for this incident.':
      'Walang magagawa para sa insidenteng ito.',
  'Reset password': 'I-reset ang password',
  'Deactivate account': 'I-deactivate ang account',
  'Reactivate account': 'I-reactivate ang account',
  // The Coordinator's Responders (COO-22) and Add a Responder (COO-22b).
  'You create Responder accounts. Your Admin creates Coordinators.':
      'Ikaw ang gumagawa ng mga Responder account; ang Admin mo, ng mga Coordinator account.',
  'Add a Responder': 'Magdagdag ng Responder',
  '1 account': '1 account',
  '{n} accounts': '{n} account',
  'Loading your responders…': 'Nilo-load ang mga responder mo…',
  'No accounts yet': 'Wala pang account',
  'Accounts you create appear here.':
      'Dito lalabas ang mga account na gagawin mo.',
  'Not signed in yet': 'Hindi pa nakaka-sign in',
  'Not signed in yet.': 'Hindi pa nakaka-sign in.',
  'Created {when}': 'Ginawa: {when}',
  '{created}, and not signed in yet.': '{created}. Hindi pa nakaka-sign in.',
  'If they lost the email with their link, “Forgot password?” sends a new one.':
      'Kung nawala nila ang email na may link, magpapadala ng bago ang “Nakalimutan ang password?”.',
  'Reset password makes a new one to hand over.':
      'Gagawa ang I-reset ang password ng bagong password na maibibigay mo.',
  'Can sign in and go to incidents.':
      'Makakapag-sign in at makakapunta sa mga insidente.',
  'On a run now.': 'Nasa run ngayon.',
  'Deactivated. They cannot sign in; their history stays.':
      'Naka-deactivate. Hindi sila makakapag-sign in; mananatili ang kasaysayan nila.',
  'Responder account': 'Account ng responder',
  'Account created for {name}': 'Nagawa ang account ni {name}',
  'Shown only once': 'Isang beses lang ipapakita',
  'The email did not go': 'Hindi naipadala ang email',
  'They join your organisation only': 'Sa organisasyon mo lang sila kasali',
  'Enter their first name.': 'Ilagay ang pangalan nila.',
  'Enter their surname.': 'Ilagay ang apelyido nila.',
  'They sign in as {address}.': 'Magsa-sign in sila bilang {address}.',
  'Working out their sign-in address…':
      'Inaalam ang address nila sa pag-sign in…',
  'Their sign-in address is made from their name.':
      'Gagawin mula sa pangalan nila ang address nila sa pag-sign in.',
  'Position (optional)': 'Posisyon (opsyonal)',
  'For example, Driver or Nozzle': 'Halimbawa, Driver o Nozzle',
  'Responders see the incidents that ask for your agency. They can’t create accounts.':
      'Makikita ng mga responder ang mga insidenteng humihingi ng ahensiya mo. Hindi sila makakagawa ng account.',
  'The account was not made': 'Hindi nagawa ang account',
  'Give {name} a new password?': 'Bigyan ng bagong password si {name}?',
  'Their current password stops working. You will see the new one once, to hand over.':
      'Hindi na gagana ang kasalukuyang password nila. Isang beses mo lang makikita ang bago, para ibigay.',
  'Deactivate {name}?': 'I-deactivate si {name}?',
  'They are on a response now; it will be released. They will not be able to sign in. Their history stays.':
      'Nasa pagresponde sila ngayon; aalisin sila roon. Hindi na sila makakapag-sign in. Mananatili ang kasaysayan nila.',
  'They will not be able to sign in. Their history stays, and you can reactivate the account later.':
      'Hindi na sila makakapag-sign in. Mananatili ang kasaysayan nila, at puwede mong i-reactivate ang account mamaya.',
  'Deactivate': 'I-deactivate',
  '{name} can no longer sign in.': 'Hindi na makakapag-sign in si {name}.',
  '{name} can sign in again with their last password.':
      'Makakapag-sign in ulit si {name} gamit ang huling password nila.',
  'Deactivated': 'Naka-deactivate',
  'On a run': 'Nasa run',
  'First name': 'Pangalan',
  'Juan': 'Juan',
  'Surname': 'Apelyido',
  'Dela Cruz': 'Dela Cruz',
  'name@gmail.com': 'name@gmail.com',
  'Give {name} these to sign in with.':
      'Ibigay kay {name} ang mga ito para makapag-sign in.',
  'Give {name} this password to sign in with.':
      'Ibigay kay {name} ang password na ito para makapag-sign in.',
  'Copy {label}': 'Kopyahin ang {label}',
  '{label} copied.': 'Nakopya ang {label}.',
  'One report, no spread yet': 'Isang report, wala pang pagkalat',
  'Spread {value} m': 'Kalat {value} m',
  'Corroboration (×0.4)': 'Pagpapatibay (×0.4)',
  '{reports} reports, full weight': '{reports} report, buong bigat',
  '{reports} of 10 reports': '{reports} sa 10 report',
  'Spatial agreement (×0.3)': 'Pagtutugma ng lokasyon (×0.3)',
  'Source credibility (×0.3)': 'Tiwala sa mga nag-report (×0.3)',
  'Reporters average {value}%': 'Average ng mga nag-report {value}%',
  'Progress: {value}, step {value2} of {count}':
      'Progreso: {value}, hakbang {value2} sa {count}',
  'Location unknown': 'Hindi alam ang lokasyon',
  'under way': 'nagaganap',
  'not under way': 'hindi nagaganap',
  'You can': 'Puwede mong',
  "You can't": 'Hindi mo puwedeng',
  'On-scene requests': 'Mga request mula sa lugar',
  'Locked': 'Naka-lock',
  'Unlocked · {label}': 'Naka-unlock · {label}',
  'Pick the fire type to unlock requests.':
      'Piliin ang uri ng sunog para ma-unlock ang mga request.',
  'You’re marked safe · {at}': 'Minarkahan kang ligtas · {at}',
  'Recorded for this fire. You won’t be alerted about it again.':
      'Naitala para sa sunog na ito. Hindi ka na aalertuhan tungkol dito.',
  'Help requested · {at}': 'Humingi ng tulong · {at}',
  'The responding team now sees your location and phone number.':
      'Nakikita na ng rumerespondeng team ang lokasyon at numero ng phone mo.',
  'In danger right now? Call 911': 'Nasa panganib ka ngayon? Tumawag sa 911',
  'Counted in this fire’s safety roll call.':
      'Kasama ka na sa safety roll call ng sunog na ito.',
  'You’re not in the area': 'Wala ka sa lugar',
  'No more alerts or roll call for this incident.':
      'Wala nang alerto o roll call para sa insidenteng ito.',
  'Ignore': 'Huwag pansinin',
  'Are you safe?': 'Ligtas ka ba?',
  'Saving your answer…': 'Sine-save ang sagot mo…',
  'Safe': 'Ligtas',
  'Need help': 'Kailangan ng tulong',
  'Not in area': 'Wala sa lugar',
  'Need help · {raisedAt}': 'Kailangan ng tulong · {raisedAt}',
  'Seen {seenAt}': 'Nakita {seenAt}',
  'Citizen needs help': 'Kailangan ng tulong ng mamamayan',
  'Call': 'Tumawag',
  'Show on map': 'Sa mapa',
  'Visible to the responding Captain only — never to other citizens.':
      'Nakikita lang ng rumerespondeng Captain — hindi kailanman ng ibang mamamayan.',
  '{votes} citizens': '{votes} mamamayan',
  'Citizens report fire out': 'Iniulat ng mga mamamayan na patay na ang sunog',
  '{citizens} said the fire looks out':
      'Sinabi ng {citizens} na mukhang patay na ang sunog',
  '{citizens} {window}. Only you can mark fire out.':
      '{citizens} {window}. Ikaw lang ang puwedeng magmarka ng fire out.',
  'Seen {seenAt}. Mark fire out once you have confirmed it on scene.':
      'Nakita {seenAt}. Markahang fire out kapag nakumpirma mo na ito sa lugar.',
  'Writing the CIAR': 'Isinusulat ang CIAR',
  'The CIAR couldn’t be generated': 'Hindi nagawa ang CIAR',
  'Your Post-Incident Report is saved. Give your Admin the reference above.':
      'Naka-save ang Post-Incident Report mo. Ibigay sa Admin mo ang reference sa itaas.',
  'CIAR attached': 'Nakalakip ang CIAR',
  'CIAR · {reference}': 'CIAR · {reference}',
  'View': 'Tingnan',
  'Urgency': 'Gaano kaapurahan',
  'Enter an estimate, like 2,000 litres.':
      'Maglagay ng tantiya, tulad ng 2,000 litro.',
  'Say what you need, like a 10 m ladder.':
      'Sabihin ang kailangan mo, tulad ng 10 m na hagdan.',
  'Pick the agency to ask.': 'Piliin ang ahensiyang hihingan.',
  'Pick a level.': 'Pumili ng antas.',
  'Pick how urgent it is.': 'Piliin kung gaano ito kaapurahan.',
  'Your request was not sent. Check your connection and send it again.':
      'Hindi naipadala ang request mo. Tingnan ang connection mo at ipadala ulit.',
  'Your Admin can ask other organizations for water.':
      'Puwedeng humingi ng tubig ang Admin mo sa ibang organisasyon.',
  'Send request': 'Ipadala ang request',
  'Need equipment': 'Kailangan ng kagamitan',
  'Say exactly what you need.': 'Sabihin nang eksakto ang kailangan mo.',
  'Need backup': 'Kailangan ng backup',
  'Pick the agency. Your Admin asks its Admins.':
      'Piliin ang ahensiya. Ang Admin mo ang hihiling sa mga Admin nito.',
  'Your Admin sends this to the BFP. Only BFP sets the alarm level.':
      'Ipapadala ito ng Admin mo sa BFP. BFP lang ang nagtatakda ng antas ng alarma.',
  'Send escalation request': 'Ipadala ang request',
  'Estimated amount': 'Tantiyang dami',
  'Rough is fine — gallons or litres.': 'Puwede ang tantiya — galon o litro.',
  'e.g. 2,000 litres': 'hal. 2,000 litro',
  'What do you need?': 'Ano ang kailangan mo?',
  'e.g. Extension ladder, 10 m. Two SCBA sets.':
      'hal. Extension ladder, 10 m. Dalawang SCBA set.',
  'Which agency?': 'Aling ahensiya?',
  'Propose a level': 'Magmungkahi ng antas',
  'Now: {currentLevel}': 'Ngayon: {currentLevel}',
  '{areaLabel} — {label} · step 2 of 2':
      '{areaLabel} — {label} · hakbang 2 sa 2',
  '{label} — which kind?': '{label} — anong uri?',
  'Pick the closest match. The Captain can correct it later.':
      'Piliin ang pinakamalapit. Maitatama ito ng Captain mamaya.',
  'Pick one to confirm': 'Pumili ng isa para kumpirmahin',
  'Confirm {label} — {_subtype}': 'Kumpirmahin ang {label} — {_subtype}',
  ' — arrived {arrivedAt}': ' — dumating {arrivedAt}',
  '{areaLabel}{arrived} · required': '{areaLabel}{arrived} · kailangan',
  'What’s burning?': 'Ano ang nasusunog?',
  'Continue': 'Magpatuloy',
  'Confirm {label}': 'Kumpirmahin ang {label}',
  'Menu': 'Menu',
  'Staff': 'Staff',
  'Everyone responding stands down. The incident waits in To file for your post-incident report.':
      'Titigil ang lahat ng rumeresponde. Maghihintay ang insidente sa Ifa-file para sa post-incident report mo.',
  '{unit} stands down. The incident waits in To file for your post-incident report.':
      'Titigil ang {unit}. Maghihintay ang insidente sa Ifa-file para sa post-incident report mo.',
  '{units} stand down. The incident waits in To file for your post-incident report.':
      'Titigil ang {units}. Maghihintay ang insidente sa Ifa-file para sa post-incident report mo.',
  '1 Post-Incident Report to file': '1 Post-Incident Report ang ifa-file',
  '{n} Post-Incident Reports to file': '{n} Post-Incident Report ang ifa-file',
  'Hand these over in person. The password is shown only this once.':
      'Ibigay ang mga ito nang personal. Isang beses lang ipinapakita ang password.',
  'False alarm — no fire found': 'False alarm — walang nakitang sunog',
  'Duplicate of another incident': 'Kapareho ng ibang insidente',
  'Not an emergency': 'Hindi emergency',
  'Prank or misuse': 'Biro o maling paggamit',
  'Codes': 'Mga code',
  'Merged': 'Pinagsama',
  'Kept separate': 'Pinanatiling hiwalay',
  'Acknowledged': 'Na-acknowledge',
  'Closed': 'Sarado',
  'Pick the fire type first': 'Piliin muna ang uri ng sunog',
  'Request to your Admin': 'Request sa Admin mo',
  'Say what you need': 'Sabihin ang kailangan mo',
  'Pick an agency': 'Pumili ng ahensiya',
  'Your Admin asks BFP': 'Ang Admin mo ang hihiling sa BFP',
  'I am safe': 'Ligtas ako',
  'Counts you in the roll call': 'Kasama ka sa roll call',
  'I need help': 'Kailangan ko ng tulong',
  'The responding team sees where you are':
      'Makikita ng rumerespondeng team kung nasaan ka',
  'Not in the area': 'Wala sa lugar',
  // Figma CIT-10: the nearby alert.
  'Nearby alert': 'Alerto sa malapit',
  'Fire reported near you': 'May iniulat na sunog malapit sa iyo',
  '{distance} from you': '{distance} mula sa iyo',
  'Nearby': 'Malapit',
  'Back to map': 'Bumalik sa mapa',
  'You are here': 'Nandito ka',
  // The roll call on the team's screens (Figma C11c, C11d; v1.12.55).
  'Only the responding Coordinator and units see this.':
      'Ang rumerespondeng Coordinator at mga unit lang ang nakakakita nito.',
  'Show number': 'Ipakita ang numero',
  'Hide number': 'Itago ang numero',
  'Number ending in {last}': 'Numerong nagtatapos sa {last}',
  'No number on file': 'Walang numerong nakatala',
  'Could not open the phone app.': 'Hindi mabuksan ang phone app.',
  'north': 'hilaga',
  'north-east': 'hilagang-silangan',
  'east': 'silangan',
  'south-east': 'timog-silangan',
  'south': 'timog',
  'south-west': 'timog-kanluran',
  'west': 'kanluran',
  'north-west': 'hilagang-kanluran',
  '{distance} {direction} of the fire': '{distance} sa {direction} ng sunog',
  'At the fire': 'Nasa mismong sunog',
  'Location not shared. Call them to find them.':
      'Hindi naibahagi ang lokasyon. Tawagan sila para mahanap.',
  'Location shared': 'Naibahagi ang lokasyon',
  'Safety roll call · 100 m': 'Roll call ng kaligtasan · 100 m',
  'Updated {time}': 'Na-update {time}',
  'within 100 m in the last {minutes} min':
      'sa loob ng 100 m sa nakaraang {minutes} min',
  'Needs help': 'Kailangan ng tulong',
  // Figma CIT-22 and CIT-22B: "Fire looks out?" on scene.
  'Fire Incident': 'Insidente ng sunog',
  'Responders are on scene': 'Nasa lugar na ang mga responder',
  'Arrived {time}': 'Dumating {time}',
  'fire type: {type}': 'uri ng sunog: {type}',
  'Read fire safety guides': 'Basahin ang mga gabay sa kaligtasan sa sunog',
  'You are within 100 m of the fire near {street}.':
      'Nasa loob ka ng 100 m mula sa sunog malapit sa {street}.',
  'Only tap if you can see the fire is out. The Captain still decides.':
      'I-tap lang kung nakikita mong patay na ang sunog. Ang Captain pa rin ang magpapasya.',
  'Fire looks out': 'Mukhang patay na',
  'Sent {time} — thank you': 'Naipadala {time} — salamat',
  'Sent — thank you': 'Naipadala — salamat',
  '1 citizen nearby says the fire looks out.':
      '1 mamamayan sa malapit ang nagsabing mukhang patay na ang sunog.',
  '{n} citizens nearby say the fire looks out.':
      '{n} mamamayan sa malapit ang nagsabing mukhang patay na ang sunog.',
  'The Captain marks fire out once it is confirmed on scene.':
      'Mamarkahan ng Captain na fire out kapag nakumpirma ito sa lugar.',
  'Turn on location so RepLiT can check you are near the fire.':
      'I-on ang lokasyon para matiyak ng RepLiT na malapit ka sa sunog.',
  'You are more than 100 m from the fire, so your vote was not sent.':
      'Mahigit 100 m ang layo mo sa sunog, kaya hindi naipadala ang boto mo.',
  'Responders are no longer on scene, so your vote was not sent.':
      'Wala na sa lugar ang mga responder, kaya hindi naipadala ang boto mo.',
  'Report opens the camera. Ignore stops alerts for this fire.':
      'Bubuksan ng Report ang camera. Ihihinto ng Huwag pansinin ang mga alerto para sa sunog na ito.',
  'Unit not recorded': 'Hindi nakatala ang unit',
  'Coordinator': 'Coordinator',

  // v1.12.34: the loader, and Theme with System.
  'Loading': 'Naglo-load',
  'Theme': 'Tema',
  'THEME': 'TEMA',
  'System': 'Sistema',
  'Light': 'Maliwanag',
  'Dark': 'Madilim',
  'Follows your phone, light or dark':
      'Sumusunod sa phone mo, maliwanag man o madilim',
  'Light or dark screens': 'Maliwanag o madilim na screen',
  'The map keeps its own style.': 'May sariling istilo ang mapa.',

  // v1.12.34: 18 and over, staff reports, what is burning.
  'You must be 18 or older to use RepLiT.':
      'Kailangang 18 taong gulang ka pataas para magamit ang RepLiT.',
  'Date of birth · 18 or older': 'Petsa ng kapanganakan · 18 pataas',
  'You report as staff — counted as fully trusted.':
      'Nag-uulat ka bilang staff — buong pinagkakatiwalaan ang report mo.',
  'You report as {who} — counted as fully trusted.':
      'Nag-uulat ka bilang {who} — buong pinagkakatiwalaan ang report mo.',
  'REPORT A FIRE': 'MAG-REPORT NG SUNOG',
  'Report a fire': 'Mag-report ng sunog',
  'Waiting for the unit on scene to say':
      'Hinihintay ang sasabihin ng unit na nasa lugar',
  'Required on scene. Pick the fire type.':
      'Kailangan pagdating sa lugar. Piliin ang uri ng sunog.',
  'Fire type': 'Uri ng sunog',
  'Fire type set: {label}.': 'Naitakda ang uri ng sunog: {label}.',
  'Could not save the fire type. Check your connection.':
      'Hindi na-save ang uri ng sunog. Tingnan ang koneksyon mo.',

  // v1.12.35: one phone per account.
  'OPENED ON ANOTHER PHONE': 'BINUKSAN SA IBANG PHONE',
  'Your RepLiT account was signed in on another phone. Only one phone can use it at a time.':
      'Na-sign in ang RepLiT account mo sa ibang phone. Isang phone lang ang puwedeng gumamit nito.',
  'If that was not you, sign in again and change your password.':
      'Kung hindi ikaw iyon, mag-sign in ulit at palitan ang password mo.',

  // v1.12.36: a suspended or revoked organisation.
  "Your organization's RepLiT access is suspended. Ask the central hub why, and when it will be restored.":
      'Suspendido ang access ng organisasyon mo sa RepLiT. Tanungin ang central hub kung bakit, at kung kailan ito maibabalik.',
  'Your organization has been removed from RepLiT. Ask the central hub if you think this is a mistake.':
      'Inalis na ang organisasyon mo sa RepLiT. Tanungin ang central hub kung sa tingin mo ay pagkakamali ito.',

  // v1.12.37: National ID as the Figma frames take it (16, 20, 20B, 20C,
  // 20D, 21) and the Verification channels (15).
  'National ID · +50%': 'National ID · +50%',
  'VERIFY WITH YOUR ID': 'MAG-VERIFY GAMIT ANG ID MO',
  "Take three photos: both sides of your National ID card, then your face. An admin checks them, and the card's QR code on PSA's PhilSys Check.":
      'Kumuha ng tatlong litrato: ang magkabilang panig ng National ID card mo, saka ang mukha mo. Susuriin ito ng admin, pati ang QR code ng card sa PhilSys Check ng PSA.',
  'What you need': 'Ang kailangan mo',
  'Your National ID card': 'Ang National ID card mo',
  'Your PhilID card or ePhilID, not a photo of it':
      'Ang PhilID card o ePhilID mo, hindi litrato nito',
  'Good light': 'Maliwanag na lugar',
  'Your face and the card clearly visible':
      'Malinaw na kita ang mukha mo at ang card',
  'About two minutes': 'Mga dalawang minuto',
  'You can stop and start again later': 'Puwede kang tumigil at bumalik mamaya',
  'You can report fires without it.':
      'Makakapag-report ka ng sunog kahit wala ito.',
  'Take ID photo': 'Kunan ang ID',
  'ID front': 'Harap ng ID',
  'ID back': 'Likod ng ID',
  'Your face': 'Ang mukha mo',
  'Fit all four corners of the card inside the frame.':
      'Ipasok sa frame ang apat na sulok ng card.',
  'Turn the card over. Fit all four corners inside the frame.':
      'Baligtarin ang card. Ipasok sa frame ang apat na sulok nito.',
  'Keep your face inside the oval. Look straight at the camera.':
      'Panatilihin ang mukha mo sa loob ng oval. Tumingin nang diretso sa camera.',
  '{photo}, taken': '{photo}, nakuha na',
  '{photo}, now': '{photo}, ngayon',
  'CHECK YOUR PHOTOS': 'TINGNAN ANG MGA LITRATO MO',
  '{photo} taken': 'Nakuha na ang {photo}',
  'You can retake one without losing the others.':
      'Puwedeng kunan ulit ang isa nang hindi nawawala ang iba.',
  'All four corners should be visible': 'Dapat kita ang apat na sulok',
  'Mirrored, as you saw it': 'Nakasalamin, gaya ng nakita mo',
  "Sending them means you agree to an admin checking your card's QR code on PSA's PhilSys Check, where PSA records the date, your first name and the result. The photos stay private and are deleted once it is decided.":
      'Sa pagpapadala, pumapayag kang suriin ng admin ang QR code ng card mo sa PhilSys Check ng PSA, kung saan itinatala ng PSA ang petsa, ang first name mo at ang resulta. Pribado ang mga litrato at buburahin kapag napagpasyahan na.',
  'Not sent': 'Hindi naipadala',
  'Send for review': 'Ipadala para suriin',
  'Could not send. Check your connection and try again.':
      'Hindi naipadala. Tingnan ang koneksyon mo at subukan ulit.',
  'National ID · in review': 'National ID · sinusuri',
  'SENT FOR REVIEW': 'NAIPADALA PARA SURIIN',
  "An admin checks them, with the QR code on PSA's PhilSys Check. We'll notify you when it's done.":
      'Susuriin ito ng admin, kasama ang QR code sa PhilSys Check ng PSA. Aabisuhan ka namin kapag tapos na.',
  'Captured': 'Nakuha na',
  'Admin review': 'Pagsusuri ng admin',
  'Waiting for an admin': 'Naghihintay sa admin',
  'You can still send reports.': 'Makakapagpadala ka pa rin ng mga report.',
  'Back to profile': 'Bumalik sa profile',
  'Verified by SMS code': 'Na-verify sa SMS code',
  'Checked by an administrator': 'Nasuri na ng administrator',
  'Camera only — the photo and selfie must be live':
      'Camera lang — dapat live ang litrato at selfie',

  // v1.12.37: the LIT tutorial, replayed from Help.
  'Replay the tutorial': 'Ulitin ang tutorial',
  'Practice a report with Lit. Nothing is sent.':
      'Mag-practice ng report kasama si Lit. Walang naipapadala.',

  // v1.12.37: only the first fire team says what is burning.
  'Waiting for the first team on scene': 'Hinihintay ang unang team sa lugar',

  // v1.12.38: the LIT tutorial's practice report, on the real screens.
  'For practice, tap the shutter to use a drawing instead.':
      'Para sa practice, i-tap ang shutter para gumamit ng drawing.',
  'Near you (practice)': 'Malapit sa iyo (practice)',
  'Practice report': 'Practice na report',
  'Practice done. A real report ends when the fire is out.':
      'Tapos na ang practice. Nagtatapos ang totoong report kapag patay na ang sunog.',
  'A practice: nothing was sent. A real report moves like this.':
      'Practice lang ito: walang naipadala. Ganito umuusad ang totoong report.',
  'Nothing was sent or stored': 'Walang naipadala o naitago',
  'In a real report, neighbours within 100 m are alerted too':
      'Sa totoong report, inaalertuhan din ang mga kapitbahay sa loob ng '
      '100 m',
  'You have a report in progress. Replay the tutorial once it is done.':
      'May report kang kasalukuyang inaasikaso. Ulitin ang tutorial kapag '
      'tapos na ito.',
  // v1.12.44: QA fixes and Google Play (account deletion, privacy, offline).
  'RepLiT did not answer. Check your signal and try again. Hotlines still work.':
      'Hindi sumagot ang RepLiT. Tingnan ang signal mo at subukan ulit. Gumagana pa rin ang mga hotline.',
  'No internet. Turn on mobile data or Wi-Fi. Hotlines still work.':
      'Walang internet. I-on ang mobile data o Wi-Fi. Gumagana pa rin ang mga hotline.',
  'No internet connection. Turn on mobile data or Wi-Fi, then try again.':
      'Walang internet connection. I-on ang mobile data o Wi-Fi, saka subukan ulit.',
  'Use letters only. Spaces, periods, apostrophes and hyphens are fine.':
      'Mga letra lang. Puwede ang space, tuldok, apostrophe at gitling.',
  'No email can reach this address. Check it for typos, or use another one.':
      'Walang email na makakarating sa address na ito. Tingnan kung may mali sa pagkaka-type, o gumamit ng iba.',
  'Read the privacy policy': 'Basahin ang privacy policy',
  'Privacy policy': 'Privacy policy',
  'What RepLiT keeps, and why': 'Ano ang itinatago ng RepLiT, at bakit',
  'Delete my account': 'Burahin ang account ko',
  'Enter your password.': 'Ilagay ang password mo.',
  'Tick the box to confirm. Deleting an account cannot be undone.':
      'I-tick ang box para kumpirmahin. Hindi na maibabalik ang nabura na account.',
  'The password is not right.': 'Mali ang password.',
  "This is a staff account. Your organization's administrator removes it.":
      'Staff account ito. Ang administrator ng organisasyon mo ang nagbubura nito.',
  "Your account is deleted. The reports you sent stay in the barangay's incident records without your name.":
      'Nabura na ang account mo. Mananatili ang mga report na ipinadala mo sa talaan ng mga insidente ng barangay, pero wala na ang pangalan mo.',
  'Deleting your account cannot be undone.':
      'Hindi na maibabalik ang account mo kapag binura.',
  'What is deleted': 'Ano ang buburahin',
  'What is kept': 'Ano ang itatago',
  'Your sign-in and profile: name, email, mobile number, birthday, gender, language and last location.':
      'Ang sign-in at profile mo: pangalan, email, mobile number, kaarawan, kasarian, wika at huling lokasyon.',
  "This phone's alert registration, your alerts and answers.":
      'Ang pagkaka-rehistro ng phone na ito para sa alerto, ang mga alerto mo at mga sagot mo.',
  'Your verification records, and any National ID photos still held.':
      'Ang mga record ng verification mo, at anumang litrato ng National ID na nakatago pa.',
  'The reports you sent, without your name: they are part of the incident records responders and the barangay keep.':
      'Ang mga report na ipinadala mo, pero wala na ang pangalan mo: bahagi sila ng talaan ng mga insidente na itinatago ng mga responder at ng barangay.',
  'I understand that my account is deleted for good and cannot be brought back.':
      'Naiintindihan ko na mabubura nang tuluyan ang account ko at hindi na ito maibabalik.',
  'Offline': 'Offline',
  "You're offline. Reports send themselves once there is signal.":
      'Offline ka. Kusang maipapadala ang mga report kapag may signal na.',
  "You're offline. This map was saved {ago}. Reports send themselves once there is signal.":
      'Offline ka. Na-save ang mapang ito {ago}. Kusang maipapadala ang mga report kapag may signal na.',
  'Report photo. Tap to see it whole.':
      'Litrato ng report. I-tap para makita nang buo.',
  'fire out': 'patay na ang sunog',
  'Continue anyway': 'Ituloy pa rin',
  // v1.12.45: the 30-day freeze, and Restore my account.
  'This account is set to be deleted. To keep it, sign in and choose Restore my account.':
      'Nakatakdang burahin ang account na ito. Para manatili ito, mag-sign in at piliin ang Ibalik ang account ko.',
  'This account is set to be deleted on {date}. To keep it, sign in and choose Restore my account.':
      'Nakatakdang burahin ang account na ito sa {date}. Para manatili ito, mag-sign in at piliin ang Ibalik ang account ko.',
  'This account is not set to be deleted. You can sign in as usual.':
      'Hindi nakatakdang burahin ang account na ito. Puwede kang mag-sign in gaya ng dati.',
  'Deleting or restoring an account is not available just now. Try again later.':
      'Hindi pa puwedeng magbura o magbalik ng account ngayon. Subukan ulit mamaya.',
  'Restore your account?': 'Ibalik ang account mo?',
  'This account is set to be deleted. Restore it to keep using RepLiT.':
      'Nakatakdang burahin ang account na ito. Ibalik ito para patuloy na magamit ang RepLiT.',
  'This account is set to be deleted on {date}. Restore it to keep using RepLiT.':
      'Nakatakdang burahin ang account na ito sa {date}. Ibalik ito para patuloy na magamit ang RepLiT.',
  'Restore my account': 'Ibalik ang account ko',
  'Sign in with your email to restore your account.':
      'Mag-sign in gamit ang email mo para maibalik ang account mo.',
  'Your account is restored. Signing you in…':
      'Naibalik na ang account mo. Sina-sign in ka na…',
  'Your account is frozen and will be deleted in 30 days. To keep it, sign in before then and choose Restore my account.':
      'Naka-freeze na ang account mo at buburahin ito pagkalipas ng 30 araw. Para manatili ito, mag-sign in bago noon at piliin ang Ibalik ang account ko.',
  'Your account is frozen and will be deleted on {date}. To keep it, sign in before then and choose Restore my account.':
      'Naka-freeze na ang account mo at buburahin ito sa {date}. Para manatili ito, mag-sign in bago noon at piliin ang Ibalik ang account ko.',
  'Your account is frozen for 30 days first, then deleted for good. You can restore it any time in those 30 days.':
      'Ifi-freeze muna ang account mo nang 30 araw, saka buburahin nang tuluyan. Puwede mo itong ibalik anumang oras sa loob ng 30 araw na iyon.',
  'What happens': 'Ano ang mangyayari',
  'Right away': 'Agad-agad',
  'You are signed out on every phone, and RepLiT stops sending you alerts.':
      'Masa-sign out ka sa lahat ng phone, at hihinto ang mga alerto ng RepLiT sa iyo.',
  'For 30 days': 'Sa loob ng 30 araw',
  'Your account is kept, frozen. To keep it, sign in and choose Restore my account.':
      'Nakatago at naka-freeze ang account mo. Para manatili ito, mag-sign in at piliin ang Ibalik ang account ko.',
  'After 30 days': 'Pagkalipas ng 30 araw',
  'Your sign-in and profile (name, email, mobile number, birthday, gender, language and last location), your alerts and any National ID photos are deleted for good.':
      'Buburahin nang tuluyan ang sign-in at profile mo (pangalan, email, mobile number, kaarawan, kasarian, wika at huling lokasyon), ang mga alerto mo at anumang litrato ng National ID.',
  'What stays': 'Ano ang mananatili',
  "The reports you sent stay in the barangay's incident records, without your name.":
      'Mananatili sa talaan ng mga insidente ng barangay ang mga report na ipinadala mo, pero wala na ang pangalan mo.',
  'I understand that my account is frozen now and deleted for good after 30 days unless I restore it.':
      'Naiintindihan ko na ifi-freeze ngayon ang account ko at buburahin nang tuluyan pagkalipas ng 30 araw kung hindi ko ito ibabalik.',
  // v1.12.46: five wrong passwords and the account waits; or everyone is
  // signing in at once.
  'Too many wrong passwords for this account. Wait {n} min, then try again, or tap Forgot password?.':
      'Sobrang dami ng maling password para sa account na ito. Maghintay ng {n} minuto, saka subukan ulit, o i-tap ang Nakalimutan ang password?.',
  'Too many people are signing in right now. Wait a few minutes, then try again.':
      'Sobrang daming nagsa-sign in ngayon. Maghintay ng ilang minuto, saka subukan ulit.',
  // v1.12.47: Log out asks first.
  'Log out?': 'Mag-log out?',
  'This phone gets no fire alerts until you sign in again.':
      'Walang alerto sa sunog ang phone na ito hanggang mag-sign in ka ulit.',
  // v1.12.48: updates download in the background.
  'RepLiT {v}': 'RepLiT {v}',
  'Downloading the update': 'Dina-download ang update',
  'The update is downloaded': 'Na-download na ang update',
  'Tap to install RepLiT {v}.': 'I-tap para i-install ang RepLiT {v}.',
  'Waiting for a connection…': 'Naghihintay ng koneksiyon…',
  // v1.12.52: prank reports pause reporting, step by step.
  'Reporting': 'Pag-report',
  'Reporting paused': 'Naka-pause ang pag-report',
  'Reporting removed': 'Tinanggal ang pag-report',
  'You can send reports': 'Puwede kang mag-report',
  'You can send reports again on {when}': 'Puwede ka ulit mag-report sa {when}',
  'You can send reports again on {when}. In an emergency, call 911.':
      'Puwede ka ulit mag-report sa {when}. Kung may emergency, tumawag sa 911.',
  'You can no longer send reports': 'Hindi ka na makakapag-report',
  'You can no longer send reports after repeated prank reports. In an emergency, call 911.':
      'Hindi ka na makakapag-report dahil sa paulit-ulit na prank na report. Kung may emergency, tumawag sa 911.',
  'Your reporting is paused. In an emergency, call 911.':
      'Naka-pause ang pag-report mo. Kung may emergency, tumawag sa 911.',
  'Could not check right now. In an emergency, call 911.':
      'Hindi masuri ngayon. Kung may emergency, tumawag sa 911.',
  'You still get fire alerts.': 'Makakatanggap ka pa rin ng fire alert.',
  'This follows repeated prank reports. You may appeal below.':
      'Dahil ito sa paulit-ulit na prank na report. Puwede kang mag-apela sa ibaba.',
  'Staff found another prank report from you. Reporting is paused until a second staff member checks it.':
      'Nakita ng staff na prank ulit ang isang report mo. Naka-pause ang pag-report hanggang suriin ito ng isa pang staff.',
  'Staff found that a report you sent was a prank.':
      'Nakita ng staff na prank ang isang report na ipinadala mo.',
  'Until {when}, staff check your reports before your neighbours are alerted.':
      'Hanggang {when}, sinusuri muna ng staff ang mga report mo bago maalerto ang mga kapitbahay mo.',
  'Nothing is stopping your reports.': 'Walang pumipigil sa mga report mo.',
  'In effect': 'Umiiral',
  'Removed': 'Tinanggal',
  'removed': 'tinanggal',
  'Waiting for a second staff check':
      'Naghihintay ng pagsuri ng isa pang staff',
  'Your appeal is waiting for an answer': 'Naghihintay ng sagot ang apela mo',
  'Appeal not accepted': 'Hindi tinanggap ang apela',
  'The strike stays.': 'Mananatili ang strike.',
  'Appeal accepted': 'Tinanggap ang apela',
  'The strike was removed.': 'Tinanggal ang strike.',
  'Appeal this strike': 'Mag-apela sa strike na ito',
  'Appeal sent. You will get the answer in RepLiT.':
      'Naipadala ang apela. Makukuha mo ang sagot sa RepLiT.',
  'How strikes work': 'Paano gumagana ang mga strike',
  '1st strike: reporting paused for 24 hours':
      'Unang strike: naka-pause ang pag-report nang 24 oras',
  '2nd strike: paused for 7 days, then 30 days of staff checks':
      'Ikalawang strike: naka-pause nang 7 araw, saka 30 araw na sinusuri muna ng staff',
  '3rd strike: paused for 30 days, then 90 days of staff checks':
      'Ikatlong strike: naka-pause nang 30 araw, saka 90 araw na sinusuri muna ng staff',
  '4th strike: no reporting until an appeal is granted':
      'Ikaapat na strike: walang pag-report hangga’t hindi tinatanggap ang apela',
  'Only pranks count, never honest mistakes. A strike ends 12 months after it is given.':
      'Prank lang ang binibilang, hindi kailanman ang tapat na pagkakamali. Natatapos ang strike 12 buwan matapos itong ibigay.',
  'Earlier strikes': 'Mga naunang strike',
  'What a false alarm costs': 'Ang kapalit ng maling alarma',
  'Before you report again': 'Bago ka mag-report ulit',
  'An honest mistake never counts. In an emergency, call 911.':
      'Hindi kailanman binibilang ang tapat na pagkakamali. Kung may emergency, tumawag sa 911.',
  'A fire truck and its crew go to the wrong place, and a real fire waits for them.':
      'Napupunta sa maling lugar ang trak ng bumbero at ang crew nito, at naghihintay sa kanila ang totoong sunog.',
  'Your neighbours get an alert and worry for nothing.':
      'Naaalerto ang mga kapitbahay mo at nag-aalala nang walang dahilan.',
  'Giving a false or malicious fire alarm is against the Fire Code (RA 9514, Sec. 8(i)). BFP can fine up to ₱50,000.':
      'Labag sa Fire Code (RA 9514, Sec. 8(i)) ang pagbibigay ng mali o sinadyang fire alarm. Puwedeng magmulta ang BFP nang hanggang ₱50,000.',
  'Each prank report pauses your reporting for longer: 24 hours, 7 days, 30 days, then for good.':
      'Bawat prank na report, mas matagal ang pause sa pag-report mo: 24 oras, 7 araw, 30 araw, saka tuluyan na.',
  'I understand': 'Naiintindihan ko',
  'Say why this was not a prank, for example what you saw. Other staff decide, and you get the answer in RepLiT.':
      'Sabihin kung bakit hindi ito prank, halimbawa kung ano ang nakita mo. Ibang staff ang magpapasya, at makukuha mo ang sagot sa RepLiT.',
  'Your appeal': 'Ang apela mo',
  'I saw smoke from my neighbour burning leaves.':
      'Nakakita ako ng usok mula sa kapitbahay na nagsisiga ng dahon.',
  'Send appeal': 'Ipadala ang apela',
  'Could not send. Check your connection.':
      'Hindi naipadala. Tingnan ang koneksiyon mo.',
  // v1.12.52: a coordinator rejects a fire as a prank.
  'Only “Prank or misuse” gives the reporter a strike.':
      '“Biro o maling paggamit” lang ang nagbibigay ng strike sa nag-report.',
  'The first citizen who reported it gets a strike':
      'Magkaka-strike ang unang mamamayang nag-report nito',
  'Their reporting pauses: 24 hours the first time, longer each time after. Neighbours who confirmed it are not affected.':
      'Mapo-pause ang pag-report nila: 24 oras sa unang beses, mas matagal sa bawat kasunod. Hindi apektado ang mga kapitbahay na nagkumpirma.',
  'What showed it was a prank? They read this':
      'Ano ang nagpakitang prank ito? Mababasa nila ito',
  'No fire, and the photo was from the internet':
      'Walang sunog, at galing sa internet ang litrato',
  'Serious case': 'Seryosong kaso',
  'A truck went out, or a real household was targeted: at least the 3rd strike':
      'May trak na lumabas, o may totoong bahay na pinuntirya: ikatlong strike man lang',
  '{name} rejected as a prank. The reporter gets a strike.':
      'Tinanggihan ang {name} bilang prank. Magkaka-strike ang nag-report.',
  'You can leave RepLiT. The download goes on, and RepLiT tells you when it is ready.':
      'Puwede mong iwan ang RepLiT. Tuloy ang download, at sasabihan ka kapag handa na ito.',
  // v1.12.49: confirm your email before using RepLiT.
  'Wrong email? Start over': 'Mali ang email? Magsimula ulit',
  'Signed out. Sign up again with the right email.':
      'Naka-sign out ka na. Mag-sign up ulit gamit ang tamang email.',
  'Emergency now? Call 911': 'May emergency ngayon? Tumawag sa 911',
  // v1.12.49: BFP raises the alarm itself.
  'Raise the alarm?': 'Itaas ang alarma?',
  'Everyone on this fire sees the new level at once. Requests it meets are answered.':
      'Makikita agad ng lahat ng nasa sunog na ito ang bagong antas. Masasagot ang mga hiling na naabot nito.',
  '1 request waiting': '1 hiling ang naghihintay',
  '{n} requests waiting': '{n} hiling ang naghihintay',
  'Fire Volunteers asked for a higher level.':
      'Humiling ang mga Fire Volunteer ng mas mataas na antas.',
  'See requests': 'Tingnan ang mga hiling',
  'Raise to {alarmWord}': 'Itaas sa {alarmWord}',
  'Raised to {alarmWord}.': 'Itinaas sa {alarmWord}.',
  // v1.12.50: layer points drawn from street level in.
  'Zoom in to see the places you turned on':
      'Mag-zoom in para makita ang mga lugar na binuksan mo',

  // v1.12.53: a fire is called by its street, never "Area 3".
  'New incident: {name}': 'Bagong insidente: {name}',
  'Matched to {fire}': 'Naitugma sa {fire}',
  'The fire': 'Ang sunog',
  'An incident': 'Isang insidente',
  'Fires': 'Mga sunog',

  // Water sources from the staff map (v1.12.55).
  'Unverified': 'Hindi pa nasusuri',
  'Functional': 'Gumagana',
  'Non-functional': 'Hindi gumagana',
  'Nobody has checked it yet': 'Wala pang nagsusuri nito',
  'Water comes out': 'May lumalabas na tubig',
  'Dry, broken or blocked': 'Tuyo, sira o nahaharangan',
  'Check this hydrant': 'Suriin ang hydrant na ito',
  'Check this cistern': 'Suriin ang cistern na ito',
  'Saved. Every map shows it now.':
      'Naka-save na. Nasa bawat mapa na ito ngayon.',
  'A check counts for 6 months.': 'Anim na buwan ang bisa ng isang pagsusuri.',
  'Sent to an Admin to approve.': 'Naipadala na sa isang Admin para aprubahan.',
  'Checked {when}': 'Nasuri {when}',
  'Checked {when} by {by}': 'Nasuri {when} ng {by}',
  '{n} litres': '{n} litro',
  'Directions': 'Direksyon',
  'Edit details': 'I-edit ang detalye',
  'Switch off': 'I-off',
  'Edits and switching off wait for an Admin to approve.':
      'Hinihintay muna ang pag-apruba ng Admin sa pag-edit at pag-off.',
  'Could not reach the server. Check your connection and try again.':
      'Hindi maabot ang server. Tingnan ang connection mo at subukan ulit.',
  'Your answer is on every map at once.':
      'Makikita agad ang sagot mo sa lahat ng mapa.',
  'What you saw (optional)': 'Ang nakita mo (opsyonal)',
  'Weak flow at 8 PM': 'Mahina ang daloy nang 8 PM',
  'Choose a status': 'Pumili ng status',
  'Save: {status}': 'I-save: {status}',
  'Switch this water source off?': 'I-off ang water source na ito?',
  'Once an Admin approves, it leaves every map. It can be switched back on.':
      'Kapag inaprubahan ng Admin, mawawala ito sa bawat mapa. Puwede itong i-on ulit.',
  'Dried up since October': 'Natuyo na mula noong Oktubre',
  'Send for approval': 'Ipadala para aprubahan',
  'Say why to send': 'Sabihin kung bakit para maipadala',
  'An Admin checks it before it changes the map.':
      'Susuriin ito ng Admin bago nito mabago ang mapa.',
  'Name': 'Pangalan',
  'Name (optional)': 'Pangalan (opsyonal)',
  'Code (optional)': 'Code (opsyonal)',
  'Type (optional)': 'Uri (opsyonal)',
  'River, creek, pond': 'Ilog, sapa, lawa',
  'A fire truck can reach it': 'Kaya itong abutin ng fire truck',
  'Capacity in litres (optional)': 'Laman sa litro (opsyonal)',
  'Address (optional)': 'Address (opsyonal)',
  'Description (optional)': 'Paglalarawan (opsyonal)',
  'Note for the Admin (optional)': 'Mensahe para sa Admin (opsyonal)',
  'Name it to send': 'Lagyan ng pangalan para maipadala',
  'Change something to send': 'May baguhin muna para maipadala',
  'Use this spot': 'Gamitin ang puwestong ito',

  // The water list, its details and adding one (Figma COO-19; v2.0.2).
  'Water resources': 'Mga water source',
  'Water resource': 'Water source',
  'None within 1 km': 'Wala sa loob ng 1 km',
  '{n} within 1 km': '{n} sa loob ng 1 km',
  'None is mapped this close. Tap one on the map to open it.':
      'Walang nakamapa nang ganito kalapit. I-tap ang isa sa mapa para buksan ito.',
  'The nearest {n} are listed. The rest are on the map.':
      'Ang {n} pinakamalapit ang nakalista. Nasa mapa ang iba pa.',
  'View only. Fire Volunteer and BFP teams check it.':
      'Tingnan lang. Ang mga team ng Fire Volunteer at BFP ang nagsusuri nito.',
  'Choose what this map shows.': 'Piliin ang ipapakita ng mapang ito.',
  'Add a water resource': 'Magdagdag ng water source',
  'Add water resource': 'Idagdag ang water source',
  'It is on every map once an Admin approves it':
      'Lalabas ito sa bawat mapa kapag inaprubahan ng Admin',
  'Name or ID (optional)': 'Pangalan o ID (opsyonal)',
  'A body of water needs its name.': 'Kailangan ang pangalan ng anyong-tubig.',
  'For example, H-112': 'Halimbawa, H-112',
  'For example, Tripa de Gallina': 'Halimbawa, Tripa de Gallina',
  'For example, Barangay hall cistern': 'Halimbawa, cistern ng barangay hall',
  'For example, 40000': 'Halimbawa, 40000',
  'Location': 'Lokasyon',
  'Pin where it stands': 'I-pin kung nasaan ito',
  'Pinned at {place}': 'Naka-pin sa {place}',
  'Pin it on the map': 'I-pin ito sa mapa',
  'Move the map until the pin is on it.':
      'Galawin ang mapa hanggang tumapat dito ang pin.',
  'Driving directions': 'Direksyon sa pagmamaneho',
  'The server is not ready to save this yet. Try again later.':
      'Hindi pa handa ang server na i-save ito. Subukan ulit mamaya.',

  // A staff report, fire codes in LIVE (v1.12.56).
  'Reported and acknowledged. Staff on duty were alerted.':
      'Naiulat at kinilala na. Naabisuhan na ang mga staff na naka-duty.',
  'Reported. Staff on duty were alerted.':
      'Naiulat na. Naabisuhan na ang mga staff na naka-duty.',
  'Press one to record it on this incident':
      'Pumindot ng isa para maitala ito sa insidenteng ito',
  'What each code means': 'Ano ang ibig sabihin ng bawat code',

  // The barangay layer (v1.12.57).
  'Barangays': 'Mga barangay',
  // Its fire risk in three levels (v2.0.9).
  'Fire risk': 'Panganib sa sunog',
  'High fire risk': 'Mataas na panganib sa sunog',
  'Medium fire risk': 'Katamtamang panganib sa sunog',
  'Low fire risk': 'Mababang panganib sa sunog',
  'Fire risk: RepLiT estimate': 'Panganib sa sunog: tantiya ng RepLiT',

  // Fire codes pressed; gray hydrants (v1.12.58).
  'Pressed on this incident': 'Pinindot sa insidenteng ito',

  // Drawers, the fire code warning, responders' codes (v1.12.59).
  'Send {code}?': 'Ipadala ang {code}?',
  'Send {code}': 'Ipadala ang {code}',
  'Check before sending': 'Suriin muna bago ipadala',
  'It alerts Fire Volunteer and BFP coordinators with a sound.':
      'Aalertuhan nito nang may tunog ang mga coordinator ng Fire Volunteer at BFP.',
  'It alerts the coordinators of every agency on this fire with a sound.':
      'Aalertuhan nito nang may tunog ang mga coordinator ng lahat ng ahensya sa sunog na ito.',
  'It alerts medical coordinators and the central hub with a sound.':
      'Aalertuhan nito nang may tunog ang mga medical coordinator at ang central hub.',
  "It tells this fire's crews and coordinators, without a sound.":
      'Sasabihan nito nang walang tunog ang mga crew at coordinator ng sunog na ito.',
  'It does not mark the fire out.':
      'Hindi nito minamarkahang patay na ang sunog.',
  "Once sent, it stays on the incident's record.":
      'Kapag naipadala na, mananatili ito sa rekord ng insidente.',
  'You can press only the codes your team may send.':
      'Mga code lang na puwedeng ipadala ng team mo ang mapipindot mo.',
  'You can press codes while you are on this fire.':
      'Makakapindot ka ng code habang nasa sunog na ito ka.',
  'What was pressed, and every code': 'Ang mga napindot, at lahat ng code',
  'Show all {count}': 'Ipakita lahat ng {count}',
  'This incident': 'Ang insidenteng ito',

  // The alarm status (v1.12.60).
  'Alarm status': 'Antas ng alarma',
  'No alarm yet': 'Wala pang alarma',
  'Under control': 'Under control',
  'Was {level}': 'Dating {level}',
  'Raised {time}': 'Itinaas {time}',
  'Raised {time} by {who}': 'Itinaas {time} ng {who}',
  'Set {time}': 'Itinakda {time}',
  'Set {time} by {who}': 'Itinakda {time} ng {who}',
  'The fire is out.': 'Patay na ang sunog.',
  'It is no longer spreading. Stay away until the fire is out.':
      'Hindi na ito kumakalat. Lumayo hanggang sa mapatay ang sunog.',
  'The highest alarm. Stay far away and keep the roads clear.':
      'Ang pinakamataas na alarma. Lumayo nang husto at panatilihing bukas ang mga daan.',
  'It needs more firefighters and trucks. Stay away and keep the roads clear.':
      'Kailangan nito ng mas maraming bumbero at trak. Lumayo at panatilihing bukas ang mga daan.',
  'A confirmed fire. Stay away from it and keep the roads clear.':
      'Kumpirmadong sunog. Lumayo rito at panatilihing bukas ang mga daan.',
  'An alarm is set once responders confirm the fire.':
      'Itinatakda ang alarma kapag nakumpirma ng mga responder ang sunog.',
  'Withdraw': 'Bawiin',
  'Withdraw Under control?': 'Bawiin ang Under control?',
  "Everyone sees the fire's alarm level again.":
      'Makikita ulit ng lahat ang antas ng alarma ng sunog.',
  'Under control withdrawn.': 'Binawi ang Under control.',
  'This declares the fire under control: everyone, citizens too, will see it.':
      'Idedeklara nitong under control ang sunog: makikita ito ng lahat, pati ng mga mamamayan.',
  'It tells command. A Fire Volunteer or BFP coordinator declares the fire under control.':
      'Sasabihan nito ang command. Ang coordinator ng Fire Volunteer o BFP ang nagdedeklarang under control ang sunog.',

  // Requests became Alarm Escalations (v1.12.60).
  'Failed to load alarm escalations.':
      'Hindi ma-load ang mga alarm escalation.',
  'Alarm escalation': 'Alarm escalation',
  'Could not load the alarm escalations. Check your signal.':
      'Hindi ma-load ang mga alarm escalation. Tingnan ang signal mo.',
  'Alarm Escalations': 'Mga Alarm Escalation',
  'Escalations unavailable': 'Hindi available ang mga escalation',
  'Answered escalations show here.':
      'Lumalabas dito ang mga nasagot na escalation.',
  'Escalations from Fire Volunteer coordinators show here.':
      'Lumalabas dito ang mga escalation ng mga Fire Volunteer coordinator.',
  'Decline this escalation?': 'Tanggihan ang escalation na ito?',
  'No pending escalations': 'Walang naghihintay na escalation',
  'Escalation taken back.': 'Binawi ang escalation.',
  '1 escalation waiting on you': '1 escalation ang naghihintay sa iyo',
  '{n} escalations waiting on you': '{n} escalation ang naghihintay sa iyo',
  'From the alarm escalations Fire Volunteer sends':
      'Mula sa mga alarm escalation na ipinapadala ng Fire Volunteer',
  '{count} alarm escalations waiting':
      '{count} alarm escalation ang naghihintay',
  '1 escalation waiting': '1 escalation ang naghihintay',
  '{n} escalations waiting': '{n} escalation ang naghihintay',
  'See escalations': 'Tingnan ang mga escalation',
  'What is burning comes first': 'Uunahin ang kung ano ang nasusunog',
  'The alarm can be raised once the first fire team on scene says what is burning.':
      'Maitataas ang alarm kapag nasabi na ng unang fire team sa lugar kung ano ang nasusunog.',
  'Terms': 'Terms',
  'What you agree to when you use RepLiT':
      'Ang sinasang-ayunan mo sa paggamit ng RepLiT',
  'This fire is about {distance} from you':
      'Mga {distance} mula sa iyo ang sunog na ito',
  'Move away from the smoke and the fire, and keep the road clear for fire trucks. If anyone is trapped, call 911.':
      'Lumayo sa usok at sa apoy, at huwag harangan ang daan ng mga fire truck. Kung may na-trap, tumawag sa 911.',
  'Allow location to see how far this fire is from you.':
      'Payagan ang lokasyon para makita kung gaano kalayo sa iyo ang sunog na ito.',
  'RepLiT collects location data to enable fire alerts near you and "Do you see it too?" checks, even when the app is closed or not in use.':
      'Kinokolekta ng RepLiT ang location data para gumana ang mga alerto sa sunog malapit sa iyo at ang tanong na "Nakikita mo rin ba?", kahit sarado o hindi ginagamit ang app.',
  'When someone reports a fire within 100 m of you, RepLiT asks if you see it too, so responders know the fire is real. Your phone sends its location to RepLiT about every 15 minutes while you are signed in with alerts on. It is used only for these alerts, never for ads.':
      'Kapag may nag-report ng sunog sa loob ng 100 m mula sa iyo, tatanungin ka ng RepLiT kung nakikita mo rin ito, para malaman ng mga responder na totoo ang sunog. Ipinapadala ng phone mo ang location nito sa RepLiT mga bawat 15 minuto habang naka-sign in ka at naka-on ang mga alerto. Para lang ito sa mga alertong ito, hindi kailanman para sa ads.',
  'On the next screen, choose "Allow all the time".':
      'Sa susunod na screen, piliin ang "Allow all the time" (o "Payagan sa lahat ng oras").',
  'A newer version of RepLiT is ready on Google Play.':
      'May mas bagong bersyon ng RepLiT na handa na sa Google Play.',
  'A newer version is ready on Google Play.':
      'May mas bagong bersyon na sa Google Play.',
  'Update': 'I-update',
  'Open Google Play': 'Buksan ang Google Play',
  'Rate RepLiT': 'I-rate ang RepLiT',
  'Opens Google Play': 'Magbubukas ang Google Play',
  'Your review helps others find it.': 'Tulong sa iba ang review mo.',
  'Google Play': 'Google Play',
  'Update without Google Play': 'Mag-update nang walang Google Play',
  'Couldn\'t reach Google Play. Try again in a little while.':
      'Hindi maabot ang Google Play. Subukan ulit mamaya.',
  'Tap Open Google Play.': 'Pindutin ang "Buksan ang Google Play".',
  'On RepLiT\'s page, tap Uninstall, then Install.':
      'Sa page ng RepLiT, pindutin ang Uninstall (I-uninstall), tapos ang Install (I-install).',
  'Open RepLiT and sign in with the same email and password.':
      'Buksan ang RepLiT at mag-sign in gamit ang parehong email at password.',
  'RepLiT is now on Google Play': 'Nasa Google Play na ang RepLiT',
  'Updates now come from Google Play. Your account and reports stay.':
      'Sa Google Play na manggagaling ang mga update. Mananatili ang account at mga report mo.',
  'No incidents right now': 'Walang insidente sa ngayon',
  'Reports appear here as soon as they come in.':
      'Lalabas dito ang mga report pagdating ng mga ito.',
  "Couldn't load this list": 'Hindi ma-load ang listahang ito',
  "Couldn't load live incidents": 'Hindi ma-load ang mga live na insidente',
  "Couldn't load your run": 'Hindi ma-load ang run mo',
  'Check your connection, then try again.':
      'Tingnan ang iyong koneksyon, saka subukan ulit.',
  // Stage 3 (v1.12.71): the Responder and Coordinator redesign.
  'Fire report': 'Ulat ng sunog',
  '{count} unread': '{count} hindi pa nababasa',
  'you': 'ikaw',
  'Fire type set': 'Naitakda ang uri ng sunog',
  'Fire type set by {who}': 'Itinakda ni {who} ang uri ng sunog',
  '{name} marked fire out at {time}.':
      'Minarkahan ni {name} na patay na ang sunog noong {time}.',
  'Recorded from your phone': 'Naitala mula sa iyong phone',
  'Called by the Captain on scene': 'Idineklara ng Captain sa lugar ng sunog',
  '{who} acknowledged this incident at {when}.':
      'Na-acknowledge ni {who} ang insidenteng ito noong {when}.',
  // v1.12.71: arriving, and declining on scene (Figma RES-08, J4).
  'Near {street}': 'Malapit sa {street}',
  '{where} — about {distance} away': '{where} — mga {distance} ang layo',
  'I’m at the scene': 'Nandito na ako sa lugar',
  'No camera found on this phone.': 'Walang camera ang phone na ito.',
  'Use photo': 'Gamitin ang litrato',
  'What you found': 'Ang nakita mo',
  'Could not send the decline report. Check your connection.':
      'Hindi maipadala ang decline report. Tingnan ang koneksyon mo.',
  'Send decline report': 'Ipadala ang decline report',
  '{where} — declined on scene': '{where} — dineklina sa lugar',
  'What did you find?': 'Ano ang nakita mo?',
  'Two things are missing': 'Dalawang bagay ang kulang',
  'One thing is missing': 'May isang kulang',
  'Pick a category and say what you found.':
      'Pumili ng kategorya at sabihin kung ano ang nakita mo.',
  'Pick a category, then send the report.':
      'Pumili ng kategorya, saka ipadala ang report.',
  'Say what you found, then send the report.':
      'Sabihin ang nakita mo, saka ipadala ang report.',
  'This closes {name} as no emergency':
      'Isasara nito ang {name} bilang walang emergency',
  'This closes the fire near {street} as no emergency':
      'Isasara nito ang sunog malapit sa {street} bilang walang emergency',
  'No post-incident report or CIAR. The decline report stays in the audit log.':
      'Walang post-incident report o CIAR. Mananatili ang decline report sa audit log.',
  'Decline category': 'Kategorya ng pag-decline',
  'Pick one': 'Pumili ng isa',
  'What did you find instead?': 'Ano ang nakita mo sa halip?',
  'Describe it in a sentence': 'Ilarawan sa isang pangungusap',
  'Say what you found — a few words is enough.':
      'Sabihin ang nakita mo — sapat na ang ilang salita.',
  'Every organisation that saw this incident can read it.':
      'Mababasa ito ng bawat organisasyong nakakita sa insidenteng ito.',
  'Photo': 'Litrato',
  'Optional': 'Opsyonal',
  'Add a photo': 'Magdagdag ng litrato',
  'Photo added': 'May litrato na',
  'Shows what you found on scene': 'Ipinapakita ang nakita mo sa lugar',
  'Tap to take it again': 'I-tap para kunan ulit',
  'Remove the photo': 'Alisin ang litrato',
  '{where} — declined {time}': '{where} — dineklina {time}',
  'Closed — no fire found': 'Sarado — walang nakitang sunog',
  'Decline report saved': 'Na-save ang decline report',
  'No post-incident report is needed. The report is permanent in the audit log.':
      'Hindi na kailangan ng post-incident report. Permanente ang report sa audit log.',
  'Decline report': 'Ulat ng pag-decline',
  'Sent by you · {time}': 'Ipinadala mo · {time}',
  'Category': 'Kategorya',
  'Added': 'Naidagdag',
  'None added': 'Walang idinagdag',
  'Citizens told': 'Sinabihan ang mga mamamayan',
  'Prank': 'Biro',
  'Already extinguished': 'Napatay na',
  'Wrong address': 'Maling address',
  'Other': 'Iba pa',
  'Is there a fire?': 'May sunog ba?',
  'Arrived asks what is burning. Declined closes the incident as no emergency, with a short report.':
      'Sa Dumating, itatanong kung ano ang nasusunog. Sa Declined, isasara ang insidente bilang walang emergency, na may maikling report.',
  'Arrived — there is a fire': 'Dumating — may sunog',
  'Declined — no fire found': 'Declined — walang nakitang sunog',
  'Close {where} as declined?': 'Isara ang {where} bilang declined?',
  'Units stand down, and the citizens who reported are told no emergency was found.':
      'Titigil ang mga unit, at sasabihan ang mga mamamayang nag-report na walang nakitang emergency.',
  'Yes, close as declined': 'Oo, isara bilang declined',
  'Go back': 'Bumalik',
  'Declined': 'Declined',
  '{where} — arrived {time}': '{where} — dumating {time}',
  '{name} was declined on scene': 'Dineklina ang {name} sa lugar',
  'A fire team found no fire. The decline report is in the audit log.':
      'Walang nakitang sunog ang fire team. Nasa audit log ang decline report.',
  'No fire found': 'Walang nakitang sunog',

  // v1.12.71: Runs (Figma RES-12).
  '{type} fire': 'Sunog: {type}',
  '{type} fire — {street}': 'Sunog: {type} — {street}',
  'Today': 'Ngayon',
  'Yesterday': 'Kahapon',
  'Runs': 'Mga run',
  'Loading your runs…': 'Nilo-load ang mga run mo…',
  '1 run': '1 run',
  '{count} runs': '{count} run',
  '{day}, arrived {time}': '{day}, dumating {time}',
  '{day} — stood down before arrival': '{day} — pinatigil bago dumating',
  '{day}, on the way': '{day}, papunta',
  'Practice · {line}': 'Pagsasanay · {line}',
  'No runs yet': 'Wala pang run',
  'Runs you go on appear here.': 'Lalabas dito ang mga run na pupuntahan mo.',
  'No arrivals yet': 'Wala pang pagdating',
  'Runs where you reached the scene appear here.':
      'Lalabas dito ang mga run kung saan nakarating ka sa lugar.',
  'No stand-downs': 'Walang pinatigil',
  'Runs that ended before you arrived appear here.':
      'Lalabas dito ang mga run na natapos bago ka dumating.',
  'Every status you set stays in the audit log.':
      'Nananatili sa audit log ang bawat status na itinakda mo.',

  // v1.12.71: On-scene requests and "Used a hydrant?" (Figma RES-18).
  'Ask BFP to raise it': 'Hilingin sa BFP na itaas ito',
  'Requests unlock once a fire crew says what is burning.':
      'Mabubuksan ang mga request kapag sinabi ng fire crew kung ano ang nasusunog.',
  'Sent · waiting on Admin': 'Naipadala · hinihintay ang Admin',
  'Sent {time} · waiting on Admin': 'Naipadala {time} · hinihintay ang Admin',
  '{name} asked {time} · waiting on Admin':
      'Humiling si {name} {time} · hinihintay ang Admin',
  'Your team': 'Ang team mo',
  'Seen by your Admin {time}': 'Nakita ng Admin mo {time}',
  'Seen by your Admin': 'Nakita ng Admin mo',
  'Done {time}': 'Tapos na {time}',
  'Goes to your Admin · incident attached':
      'Mapupunta sa Admin mo · kalakip ang insidente',
  'Goes to your Admin — {org} · incident attached':
      'Mapupunta sa Admin mo — {org} · kalakip ang insidente',
  'Request sent to your Admin': 'Naipadala ang request sa Admin mo',
  'Could not load the water sources. Check your signal.':
      'Hindi ma-load ang mga pinagkukunan ng tubig. Tingnan ang signal mo.',
  'Saved for the CIAR': 'Naka-save para sa CIAR',
  'Used a hydrant?': 'Gumamit ng hydrant?',
  'Say if it worked, for the CIAR': 'Sabihin kung gumana, para sa CIAR',
  '{distance} from the fire': '{distance} mula sa sunog',
  'Water for the CIAR': 'Tubig para sa CIAR',
  'Pick the water source you drew from.': 'Piliin ang pinagkunan mo ng tubig.',
  'No water source mapped near this fire':
      'Walang nakamapang pinagkukunan ng tubig malapit sa sunog na ito',
  'Only sources on the map within 1 km of the fire are listed.':
      'Ang nakalista lang ay ang mga nasa mapa na nasa loob ng 1 km mula sa sunog.',
  'Your answer goes into the CIAR.': 'Papasok sa CIAR ang sagot mo.',
  'Your answer goes into the CIAR and on every map.':
      'Papasok ang sagot mo sa CIAR at sa lahat ng mapa.',
  'Did it work?': 'Gumana ba ito?',
  'Did you get water from it?': 'Nakakuha ka ba ng tubig dito?',
  'Worked': 'Gumana',
  'Did not work': 'Hindi gumana',
  'Could not save. Check your connection and try again.':
      'Hindi na-save. Tingnan ang koneksiyon mo at subukan ulit.',
  // v2.0.2: the post-incident report, the CIAR and the incident record
  // (Figma COO-13 to COO-14d).
  'Check your connection and try again.':
      'Tingnan ang connection mo at subukan ulit.',
  'File it while it is fresh in mind. It also waits in the queue, under To file.':
      'I-file ito habang sariwa pa sa isip. Naghihintay din ito sa queue, sa Ifa-file.',
  'There is no draft. After you send it, only your Admin can add corrections.':
      'Walang draft. Kapag naipadala na, Admin mo lang ang makapagdaragdag ng mga pagtatama.',
  'Fire out {time}': 'Fire out {time}',
  'Set on arrival': 'Itinakda pagdating',
  'Set on arrival · editable': 'Itinakda pagdating · mae-edit',
  'Set at {time} by {who}': 'Itinakda {time} · {who}',
  'Set at {time}': 'Itinakda {time}',
  'Set by {who}': 'Nagtakda: {who}',
  'Pick the fire type.': 'Piliin ang uri ng sunog.',
  'A fire team sets it on arrival.':
      'Itinatakda ito ng isang fire team pagdating.',
  'Not on record': 'Hindi nakatala',
  'Tick what you saw': 'I-tsek ang nakita mo',
  'Thick black — petrochemicals suspected':
      'Makapal na itim — posibleng petrochemical',
  'Grey-white — wood or paper': 'Abo-puti — kahoy o papel',
  'LPG or explosion profile': 'Palatandaan ng LPG o pagsabog',
  'Electrical arcing': 'Pagkislap ng kuryente',
  'From hydrant updates · editable': 'Mula sa update ng hydrant · mae-edit',
  'Updated by {name} {time}': 'Na-update {time} · {name}',
  'Not known': 'Hindi alam',
  'Add the water source you used': 'Idagdag ang pinagkunan mo ng tubig',
  'Add another water source': 'Magdagdag ng pinagkunan ng tubig',
  'Take it off the report': 'Alisin sa report',
  'Which source?': 'Saan kumuha?',
  'Pick the water source your team drew from.':
      'Piliin ang pinagkunan ng tubig ng team mo.',
  'From the audit log · editable': 'Mula sa audit log · mae-edit',
  '{name} — 1 unit': '{name} — 1 unit',
  '{name} — {count} units': '{name} — {count} unit',
  'No other organization answered this fire.':
      'Walang ibang organisasyong tumugon sa sunog na ito.',
  'Show the rest of the team ({count})': 'Ipakita ang iba pa sa team ({count})',
  'Count what left the unit': 'Bilangin ang inilabas mula sa unit',
  'What left the unit?': 'Ano ang inilabas mula sa unit?',
  'Count what your team took off the trucks.':
      'Bilangin ang kinuha ng team mo mula sa mga trak.',
  'One fewer {item}': 'Bawasan ng isa: {item}',
  'One more {item}': 'Dagdagan ng isa: {item}',
  '{item}: {count}': '{item}: {count}',
  'What you found and what your team did':
      'Ang nakita mo at ang ginawa ng team mo',
  'In your own words.': 'Sa sarili mong salita.',
  'Only if there was no fire': 'Kung walang sunog lang',
  'The team arrived and found no fire':
      'Dumating ang team at walang nakitang sunog',
  'Prank call': 'Prank na tawag',
  'Fire was already out': 'Patay na ang sunog pagdating',
  'Nothing found at the scene': 'Walang nakita sa lugar',
  'Say what the team found: pick one, or write it in the narrative.':
      'Sabihin kung ano ang nakita ng team: pumili ng isa, o isulat sa salaysay.',
  'As recorded · editable': 'Ayon sa nakatala · mae-edit',
  'truck': 'trak',
  'driver': 'driver',
  'crew': 'crew',
  'equipment taken': 'dinalang kagamitan',
  'what the team found': 'kung ano ang nakita ng team',
  'a fire-out time after the incident':
      'oras ng fire out na pagkatapos ng insidente',
  'Send the report?': 'Ipadala ang report?',
  'It is sent once and cannot be edited. Your Admin can add a correction.':
      'Isang beses lang itong ipinapadala at hindi na mae-edit. Puwedeng magdagdag ng pagtatama ang Admin mo.',
  'Could not send the report. Check your connection.':
      'Hindi maipadala ang report. Tingnan ang connection mo.',
  'Leave without sending?': 'Umalis nang hindi ipinapadala?',
  'There is no draft. What you filled in will be lost.':
      'Walang draft. Mawawala ang mga pinunan mo.',
  'Keep filling it in': 'Ituloy ang pagpuno',
  'Leave': 'Umalis',
  'No report from your team': 'Walang report mula sa team mo',
  'No report from': 'Walang report mula sa',
  'Stopped waiting for a team’s report':
      'Hindi na hinihintay ang report ng isang team',
  'Left the response': 'Umalis sa pagresponde',
  'Nobody going any more': 'Wala nang papunta',
  'Sent {time}': 'Ipinadala {time}',
  'CIAR attached {time}': 'Inilakip ang CIAR {time}',
  'Scene profile, water, backup, crew and narrative':
      'Lagay ng lugar, tubig, backup, crew at salaysay',
  'Checking where it stands': 'Tinitingnan kung nasaan na',
  'Starts once every team has sent its report':
      'Magsisimula kapag naipadala na ng bawat team ang report nito',
  'Built from your report and the audit log':
      'Binubuo mula sa report mo at sa audit log',
  'Stopped — your report is safe': 'Tumigil — ligtas ang report mo',
  'No CIAR for this incident': 'Walang CIAR ang insidenteng ito',
  'This server isn’t set up to write one':
      'Hindi naka-set up ang server na ito para magsulat nito',
  'Every organization on this incident can read it':
      'Mababasa ito ng bawat organisasyon sa insidenteng ito',
  'Incident closes': 'Magsasara ang insidente',
  'When the CIAR is attached': 'Kapag nakalakip na ang CIAR',
  'Waits until a CIAR is attached':
      'Naghihintay hanggang may nakalakip na CIAR',
  'When every team has sent its report':
      'Kapag naipadala na ng bawat team ang report nito',
  'Moved to your history': 'Nalipat na sa history mo',
  'Could not check on the CIAR': 'Hindi matingnan ang lagay ng CIAR',
  'Your report is saved.': 'Naka-save ang report mo.',
  'The CIAR is never edited. Something wrong in your report? Tell your Admin.':
      'Hindi kailanman ine-edit ang CIAR. May mali sa report mo? Sabihan ang Admin mo.',
  'Something wrong in your report? Tell your Admin.':
      'May mali sa report mo? Sabihan ang Admin mo.',
  'You don’t need to send it again. RepLiT tries again every ten minutes.':
      'Hindi mo na kailangang ipadala ito ulit. Sumusubok ulit ang RepLiT tuwing sampung minuto.',
  'CIAR': 'CIAR',
  'Waiting for the other teams': 'Hinihintay ang ibang team',
  'Waiting for 1 more report': 'Hinihintay ang 1 pang report',
  'Waiting for {count} more reports': 'Hinihintay ang {count} pang report',
  'The CIAR is written once every team has sent its Post-Incident Report.':
      'Isusulat ang CIAR kapag naipadala na ng bawat team ang Post-Incident Report nito.',
  'Still to send: {teams}.': 'Magpapadala pa: {teams}.',
  'Lit is writing it from your Post-Incident Report. Usually under a minute.':
      'Isinusulat ito ni Lit mula sa Post-Incident Report mo. Karaniwang wala pang isang minuto.',
  'This server isn’t set up to write one. The PDF has the reports and the audit log.':
      'Hindi naka-set up ang server na ito para magsulat nito. Nasa PDF ang mga report at ang audit log.',
  'Incident record': 'Record ng insidente',
  'Incident records': 'Mga record ng insidente',
  'The CIAR of each fire your teams reported on':
      'Ang CIAR ng bawat sunog na may report ang mga team mo',
  'The CIAR, in six parts': 'Ang CIAR, sa anim na bahagi',
  'Where its CIAR stands': 'Kung nasaan na ang CIAR nito',
  'Locked {time} · read only': 'Na-lock {time} · basahin lang',
  'Read only. Your Admin adds corrections in the audit log.':
      'Basahin lang. Ang Admin mo ang nagdadagdag ng mga pagtatama sa audit log.',
  'Correction on record': 'May nakatalang pagtatama',
  'Correction on record · {time}': 'May nakatalang pagtatama · {time}',
  'An Admin': 'Isang Admin',
  '{who} recorded a correction of {field}: {now}':
      '{who}: pagtatama sa {field}: {now}',
  '{who} recorded: {field} is {now}, not {was}.':
      '{who}: ang {field} ay {now}, hindi {was}.',
  'The CIAR below is unchanged.': 'Hindi nagbago ang CIAR sa ibaba.',
  'Part {numeral}': 'Bahagi {numeral}',
  'Part {numeral} · Locked {time}': 'Bahagi {numeral} · Na-lock {time}',
  'Reported by {name}, {time}': 'Report ni {name}, {time}',
  'and {count} more reports': 'at {count} pang report',
  'Written by AI from parts I to V. Check it against them before relying on it.':
      'Isinulat ng AI mula sa bahagi I hanggang V. Ikumpara ito sa mga iyon bago umasa rito.',
  'Record unavailable': 'Hindi ma-load ang record',
  'Records unavailable': 'Hindi ma-load ang mga record',
  'No incident records yet': 'Wala pang record ng insidente',
  'A fire is listed here once a team has sent its Post-Incident Report.':
      'Lalabas dito ang isang sunog kapag may team nang nagpadala ng Post-Incident Report nito.',
  'On record': 'Nakatala',
  'No CIAR': 'Walang CIAR',
  "A fire's CIAR is written once every team has sent its Post-Incident Report. Nobody can edit it.":
      'Isusulat ang CIAR ng isang sunog kapag naipadala na ng bawat team ang Post-Incident Report nito. Walang makakapag-edit nito.',
  'An incident closes once its CIAR is written from every team’s report. The form has no draft.':
      'Magsasara ang insidente kapag naisulat na ang CIAR nito mula sa report ng bawat team. Walang draft ang form.',
  'Sent by the Captain, for the whole team':
      'Ipinadala ng Captain, para sa buong team',
  'Post-Incident Report': 'Post-Incident Report',
  'Every report is in. The incident closes when its CIAR is attached.':
      'Naipadala na ang bawat report. Magsasara ang insidente kapag nakalakip na ang CIAR nito.',
  'done': 'tapos na',
  'stopped': 'tumigil',
  // What names a CIAR's parts and lines (lib/models/ciar.dart kCiarWords),
  // as the console says them.
  'Timeline and confidence': 'Timeline at katiyakan',
  'Scene profile': 'Lagay ng lugar',
  'Scene profile — Coordinator observations':
      'Lagay ng lugar — mga obserbasyon ng Coordinator',
  'Evidence trail': 'Mga ebidensiya',
  'Crowdsourced evidence trail': 'Mga ebidensiya mula sa mga mamamayan',
  'Command audit log': 'Audit log ng command',
  'Resources and logistics': 'Mga gamit at logistics',
  'Date': 'Petsa',
  'First report': 'Unang report',
  'Peak report volume': 'Pinakamaraming report',
  'First acknowledge': 'Unang acknowledge',
  'Arrived on scene': 'Dumating na sa lugar',
  'Fire out confirmed': 'Nakumpirmang fire out',
  'Final confidence': 'Huling katiyakan',
  'Smoke colour': 'Kulay ng usok',
  'Sound and visual signs': 'Mga narinig at nakitang palatandaan',
  'Agencies requested': 'Mga hininging ahensiya',
  'Narrative': 'Salaysay',
  'Reporters’ badges': 'Mga badge ng nag-report',
  'Citizens asked nearby': 'Mga tinanong na mamamayan sa malapit',
  'Residents asked nearby': 'Mga tinanong na mamamayan sa malapit',
  'Safety roll call': 'Roll call ng kaligtasan',
  'Said the fire looked out': 'Nagsabing mukhang patay na ang sunog',
  'Reports in the order they came in': 'Mga report ayon sa pagdating',
  'Water used': 'Tubig na nagamit',
  'Backup that arrived': 'Backup na dumating',
  'Water requested': 'Humingi ng tubig',
  'Equipment requested': 'Humingi ng gamit',
  'Backup requested': 'Humingi ng backup',
  'Fire code': 'Fire code',
  'Units': 'Mga unit',
  'Crew': 'Crew',
  'Routed to agencies': 'Ipinasa sa mga ahensiya',
  'Also acknowledged': 'Nag-acknowledge din',
  'First unit on the way': 'Papunta na ang unang unit',
  'Joined the response': 'Sumali sa pagresponde',
  'Set the fire type': 'Itinakda ang uri ng sunog',
  'Declared under control': 'Idineklarang under control',
  'Withdrew under control': 'Binawi ang under control',
  'Marked fire out': 'Minarkahang fire out',
  'Rejected the report': 'Ni-reject ang report',
  'Declined: no fire found': 'Tinanggihan: walang nakitang sunog',
  'Sent the post-incident report': 'Ipinadala ang post-incident report',
  'Closed without a CIAR': 'Isinara nang walang CIAR',
  'Merged a duplicate into this fire':
      'Isinama sa sunog na ito ang isang duplicate',
  'Kept apart from a nearby fire': 'Inihiwalay sa kalapit na sunog',
  'Asked BFP to raise the alarm': 'Hiniling sa BFP na itaas ang alarma',
  'Raised the alarm': 'Itinaas ang alarma',
  'Raised the alarm, as asked': 'Itinaas ang alarma, ayon sa request',
  'Declined the alarm request': 'Tinanggihan ang request sa alarma',
  'Cancelled the alarm request': 'Kinansela ang request sa alarma',
  'Deleted the alarm request': 'Binura ang request sa alarma',
  'Asked for help on scene': 'Humingi ng tulong sa lugar',
  'Answered a request': 'Sinagot ang isang request',
  'Recorded a water level': 'Nagtala ng antas ng tubig',
  'Used a water source': 'Gumamit ng pinagkukunan ng tubig',
  // v2.0.2: what an organization answered to a request passed on.
  'Another organization': 'Ibang organisasyon',
  '{organization} accepted {time}': 'Tinanggap ng {organization} {time}',
  '{organization} accepted it': 'Tinanggap ito ng {organization}',
  '{organization} has seen it': 'Nakita na ito ng {organization}',
  '{organization} declined {time}': 'Tinanggihan ng {organization} {time}',
  '{organization} declined it': 'Tinanggihan ito ng {organization}',
  'Passed on to {organization}': 'Ipinasa sa {organization}',
  'Declined by your Admin {time}': 'Tinanggihan ng Admin mo {time}',
  'Declined by your Admin': 'Tinanggihan ng Admin mo',
  'Open now': 'Bukas ngayon',
  'Your saved report was sent.': 'Naipadala na ang naka-save mong report.',
  'Your report is saved on this phone, not sent yet. Sign in to send it.':
      'Naka-save ang report mo sa phone na ito, hindi pa naipapadala. Mag-sign in para maipadala ito.',
  'Your {n} reports are saved on this phone, not sent yet. Sign in to send them.':
      'Naka-save ang {n} report mo sa phone na ito, hindi pa naipapadala. Mag-sign in para maipadala ang mga ito.',
  'Please enter your email.': 'Ilagay ang email mo.',
  'Please enter your password.': 'Ilagay ang password mo.',
  'Could not send the reset email. Check your connection.':
      'Hindi naipadala ang email para sa bagong password. Tingnan ang connection mo.',
  'Waiting for its location': 'Hinihintay ang location nito',
  'Location lost · last seen {when}':
      'Nawala ang lokasyon · huling nakita {when}',
  'On the way · {distance} from the fire':
      'Papunta na · {distance} mula sa sunog',
  '{n} h ago': '{n} oras ang nakalipas',
  'Added: {names}.': 'Naidagdag: {names}.',
  'Responders are on the way. Keep the street clear and stay somewhere safe.':
      'Papunta na ang mga responder. Panatilihing bukas ang daan at manatili sa ligtas na lugar.',
  'YOUR REPORT IS {status}': 'ANG REPORT MO: {status}',
  'Reported {when}': 'Na-report {when}',
  'Nearest open shelter · {distance}':
      'Pinakamalapit na bukas na shelter · {distance}',
  'Step {n} of {of}: {step}': 'Hakbang {n} sa {of}: {step}',
  'Acknowledged by {team}': 'Na-acknowledge ng {team}',
  'Seen and being checked · {when}': 'Nakita na at sinusuri · {when}',
  '{n} trucks: {names}': '{n} trak: {names}',
  '{n} TRUCKS HERE': '{n} TRAK ANG NARITO',
  '{label}, location lost': '{label}, nawala ang lokasyon',
  'Status: {status}': 'Status: {status}',
  'Report pending': 'Hinihintay ang report',
  'None yet': 'Wala pa',
  'Set': 'Naitakda',
  'Cancelled': 'Kinansela',
  'Unscored': 'Wala pang score',
  'Low': 'Mababa',
  'High': 'Mataas',
  '{list} and {last}': '{list} at {last}',
  'yesterday': 'kahapon',
  'today {time}': 'ngayong araw, {time}',
  'yesterday {time}': 'kahapon, {time}',
  'Jan': 'Ene',
  'Feb': 'Peb',
  'Mar': 'Mar',
  'Apr': 'Abr',
  'Jun': 'Hun',
  'Jul': 'Hul',
  'Aug': 'Ago',
  'Sep': 'Set',
  'Oct': 'Okt',
  'Nov': 'Nob',
  'Dec': 'Dis',
  '{n}m ago': '{n} min ang nakalipas',
  '{n}h ago': '{n} oras ang nakalipas',
  '{n}d ago': '{n} araw ang nakalipas',
  'Notification': 'Notification',
  'Structural': 'Istruktura',
  'Electrical': 'Elektrikal',
  'Vehicular': 'Sasakyan',
  'Rubbish': 'Basura',
  'Grass': 'Damo',
  'Chemical': 'Kemikal',
  'Residential': 'Bahay',
  'Commercial': 'Komersiyal',
  'Industrial': 'Industriyal',
  'High-tension wire': 'High-tension wire',
  'Transformer': 'Transformer',
  'Entrance wire': 'Entrance wire',
  'Meter': 'Metro',
  'Motorcycle': 'Motorsiklo',
  'Tricycle': 'Tricycle',
  'Sedan': 'Sedan',
  'SUV': 'SUV',
  'E-bike': 'E-bike',
  'E-car': 'E-car',
  'Firefighter': 'Bumbero',
  'Fire Volunteer and BFP Admins': 'Mga Admin ng Fire Volunteer at BFP',
  'Medical Admins': 'Mga Admin ng Medical',
  'PNP Admins': 'Mga Admin ng PNP',
  'Barangay Tanod': 'Barangay Tanod',
  'Barangay Admins': 'Mga Admin ng Barangay',
  '3D view unavailable — showing flat map.':
      'Hindi magamit ang 3D view — patag na mapa ang ipinapakita.',
  '{title}. {caption}. Tap to center the map on you.':
      '{title}. {caption}. I-tap para igitna ang mapa sa iyo.',
  'Fastest': 'Pinakamabilis',
  '{n} min faster': 'mas mabilis nang {n} min',
  'Street, barangay, city': 'Kalye, barangay, lungsod',
  'Location is off. Turn it on so responders can find you.':
      'Naka-off ang location. I-on ito para mahanap ka ng mga responder.',
  'Location permission is off. Allow it so responders can find you.':
      'Hindi pinapayagan ang location. Payagan ito para mahanap ka ng mga responder.',
  'Sharing your location with command':
      'Ibinabahagi ang location mo sa command',
  'RepLiT sends your position while you respond.':
      'Ipinapadala ng RepLiT ang location mo habang rumeresponde ka.',
  'Response location': 'Location sa pagresponde',
  'Request failed ({code}).': 'Hindi natuloy ang request ({code}).',
  'Could not load this area. Check your signal.':
      'Hindi ma-load ang lugar na ito. Tingnan ang signal mo.',
  'Could not load your reports. Check your connection.':
      'Hindi ma-load ang mga report mo. Tingnan ang connection mo.',
  'Corroboration': 'Pagpapatibay',
  '{n} reports — full weight': '{n} report — buong bigat',
  '{n} of 10 reports': '{n} sa 10 report',
  'Camera unavailable.': 'Hindi magamit ang camera.',
  '{problem} Tap to retry.': '{problem} I-tap para subukan ulit.',
  '{pct} percent. {phase}.': '{pct} porsiyento. {phase}.',
  'Gender': 'Kasarian',
  'Male': 'Lalaki',
  'Female': 'Babae',
  'Prefer not to say': 'Ayaw kong sabihin',
  'Connected': 'Konektado',
  'Enter a mobile number like 0917 123 4567.':
      'Maglagay ng mobile number gaya ng 0917 123 4567.',
  'Could not send the code. Check your signal.':
      'Hindi naipadala ang code. Tingnan ang signal mo.',
  'Enter the code from the text message.':
      'Ilagay ang code mula sa text message.',
  'Could not check the code. Check your signal.':
      'Hindi masuri ang code. Tingnan ang signal mo.',
  'Sent. It should reach this phone in a few seconds.':
      'Naipadala na. Darating ito sa phone na ito sa ilang segundo.',
  'Could not send a test alert. Check your signal.':
      'Hindi makapagpadala ng test alert. Tingnan ang signal mo.',
  '{pct}% verified': '{pct}% verified',
  'Light green': 'Mapusyaw na berde',
  'Green': 'Berde',
  'Yellow': 'Dilaw',
  'The responder': 'Ang responder',
  'Member': 'Miyembro',
  'Waiting for BFP': 'Hinihintay ang BFP',
  'You asked for {alarmWord}{when}. Ask for another level to replace it.':
      'Humiling ka ng {alarmWord}{when}. Humiling ng ibang antas para palitan ito.',
  'Take it back': 'Bawiin',
  '{areaName} is at General alarm, the highest level.':
      'Nasa General alarm na ang {areaName}, ang pinakamataas na antas.',
  '{alarmWord} · asked': '{alarmWord} · hiniling',
  'Why (optional)': 'Bakit (opsyonal)',
  'Spreading to the next house': 'Kumakalat sa katabing bahay',
  'A coordinator': 'Isang coordinator',
  // Figures and small words.
  'photo': 'litrato',
  'the list': 'ang listahan',
  'Turn the flash on': 'Buksan ang flash',
  'Turn the flash off': 'Patayin ang flash',
  'Switch camera': 'Magpalit ng camera',
  'No road route yet — showing a straight line. Trying again.':
      'Wala pang ruta sa kalsada — tuwid na linya ang ipinapakita. Sinusubukan ulit.',
  'Could not update the route. Showing the last one; trying again.':
      'Hindi ma-update ang ruta. Ang huli ang ipinapakita; sinusubukan ulit.',
  'low': 'mababa',
  'medium': 'katamtaman',
  'high': 'mataas',
  'unknown': 'hindi pa alam',
};
