h=head('Features · BeatRealms 3D','Everything BeatRealms 3D does: 333 visual styles that follow your music, a full music player, music videos up to 4K, TV and computer, and what is free.','features','Everything the app does, and what is free.')+top('features.html')
h+=page('visuals','what red',f'''<h1 class="at" id="visuals-h">Everything BeatRealms 3D can do</h1>
<p class="at lede">It plays the music on your phone, draws 3D pictures that follow it, and makes music videos. The pictures react to everything listed here. When the music stops, they rest. <a href="./index.html#listens">Mute the drums and see what stops</a></p>
<dl class="at"><div><dt>Sound</dt><dd>loudness, bass, mids, treble</dd></div><div><dt>Drums</dt><dd>kick, snare, hats</dd></div><div><dt>Music</dt><dd>notes, chords, the key</dd></div><div><dt>Song</dt><dd>build-ups and drops</dd></div></dl>
{phone("full-screen","A visual in full screen",False)}''')
def tiles_of(f):
    rows=-(-len(f['styles'])//6); o='' if f['pic'] else '<li class="say">No pictures of these on this site yet.</li>'
    for k,s in enumerate(f['styles']): o+=tile_of(f,k,s,rows)
    return o
def tile_of(f,k,s,rows):
    crown='' if s['free'] else ''
    return f'<li{f" class=pic style={chr(34)}--s:url(../assets/styles/{f["slug"]}.webp);--c:{k%6};--r:{k//6};--n:{rows}{chr(34)}" if s["at"]>=0 else ""}><span>{html.escape(s["n"])}{" · Free" if s["free"] else ""}</span></li>'
walls=[('Free',''.join(tile_of(f,k,s,-(-len(f['styles'])//6)) for f in FAM for k,s in enumerate(f['styles']) if s['free']),10)]+[(f['name'],tiles_of(f),len(f['styles'])) for f in FAM]
h+=page('styles','book black',f'''<h2 class="at" id="styles-h">See all 333 styles</h2>
<p class="at lede">Pick a family to see its styles. Every picture comes from the app. More than 700 presets come on top: styles with the settings already chosen.</p>
<div class="at fams" role="group" aria-label="Families">{"".join(f'<button type="button" data-wall="w{k}" aria-pressed="{"true" if k==0 else "false"}">{n} {c}</button>' for k,(n,_,c) in enumerate(walls))}</div>
<div class="shelf" tabindex="0" aria-label="Pictures">{"".join(f'<ul id="w{k}"{"" if k==0 else " hidden"} aria-label="{n}">{t}</ul>' for k,(n,t,_) in enumerate(walls))}</div>''')
def trio(i,cls,t,lede,items,note=''):
    li=''.join(f'<li>{cut(s,y,b,f"{n} in the app")}<div><h3>{n}</h3><p>{x}</p></div></li>' for n,s,y,b,x in items)
    return page(i,'trio '+cls,f'<h2 class="at" id="{i}-h">{t}</h2>\n<p class="at lede">{lede}</p>\n<ul style="--k:{len(items)}">{li}</ul>\n'+(f'<p class="at note">{note}</p>' if note else ''))
h+=trio('auto','white','Auto Director changes the picture for you','It studies the whole song first. When a new part begins, it changes the style, the camera and the motion. You decide what it is allowed to change.',
[('Turn it on','player',752,82,'One switch on the Player.'),('It learns the song','player-learning',632,202,'It reads “Learning song” before it starts to direct.'),('Set the rules','auto-settings',165,350,'Set what it may change, how fast it does it and by how much.')],f'Free for the first minute of each song. {PRO} covers the whole song.')
C='customize-shape'
h+=page('customize','parts plate',f'''<h2 class="at" id="customize-h">Change any style with knobs and sliders</h2>
<div class="at shot">{img(C,"Customize, open on the Shape tab")}</div>
<p class="at also">The basic controls are free. {PRO} opens every control and lets you build your own knobs.</p>
{part("l",420,16,"Ten tabs","From Colour to Camera. In Music you choose what moves on a kick, a note or a drop.",395,54,C)}
{part("l",512,14,"Sliders","Drag to change. Morph, Kaleidoscope and Detail are three of many.",458,72,C)}
{part("l",776,20,"Shuffle","Rolls new settings for the tab you are on. Undo takes them back.",750,56,C)}
{part("r",300,20,"Keep a style","The heart puts the style in Your styles.",250,70,C)}
{part("r",492,16,"Set one back","The menu beside a slider returns it to where it started.",458,72,C)}
{part("r",640,12,"Only what works","You see the controls that work on the style you chose.",590,80,C)}
{part("r",812,170,"Save as preset","Use the look again, share it, or start from more than 700 built-in presets.",750,56,C,14)}''')
h+=trio('player','yellow','A full music player, free','It plays the audio files on your phone and sorts them for you. Nothing on this page needs Pro.',
[('Library','library',38,530,'Browse tracks, albums, artists and folders. Duplicates finds songs you have twice.'),('Playlists','playlists',38,530,'Make your own, or let a smart one fill itself from rules. Imports M3U, PLS and XSPF.'),('Up next','up-next',390,530,'See which songs come next. One tap saves the queue as a playlist.'),('Sound','sound-band',390,530,'Ten bands, six presets, bass boost and loudness.'),('Timer','playback',130,530,'Sleep timer, crossfade, fades and speed.')],'Also: timed lyrics, ReplayGain, a home screen widget, a Quick Settings tile, Android Auto, and bit-perfect sound to a USB DAC.')
h+=page('other-sound','take sky',f'''<h2 class="at" id="other-sound-h">The picture can follow other sound too</h2>
<p class="at lede">Music from another app on the phone, a guitar, a speaker, or a party around you. The sound is studied on the phone and never sent anywhere.</p>
<ol><li><h3>Other apps</h3>Follows what another app is playing. Android asks for permission each time.</li><li><h3>Live input</h3>Follows the microphone.</li><li><h3>If an app says no</h3>Some music apps block this. The microphone still works then. All of it is free.</li></ol>
{cut("player-menu",60,800,"The menu on the Player, with Live input and Other apps","at")}''')
T=[('geode','Geode','cut crystal','#141b1c'),('hifi','Hi-Fi','brass and leather','#1b1814'),('glass','Glass','clear panes','#101c1f'),('vivid','Vivid','violet and pink','#1b1630'),('black','Luminous Black','true black, lit lines','#000'),('calm','Calm','flat and soft','#232323')]
h+=page('themes','six black',f'''<h2 id="themes-h">Six themes for the app</h2><p class="lede">A theme changes the buttons, the panels and the colours in every tab. All six are free. Pick one to see more of it.</p>
<ul>{"".join(f'<li style="--t:{c}"{" class=on" if k==0 else ""}>{img("theme-"+i,"")}<button type="button" data-six aria-pressed="{"true" if k==0 else "false"}"><b>{n}</b><span>{d}</span></button></li>' for k,(i,n,d,c) in enumerate(T))}</ul>''','<span id="wallpaper"></span>')
D='studio'
h+=page('studio','parts black',f'''<h2 class="at" id="studio-h">Turn a song into a music video</h2>
<div class="at shot">{img(D,"The Studio screen")}</div>
<p class="at also">The phone makes the video itself, so nothing is uploaded. Studio needs {PRO}. 4K, 60 frames and HEVC also depend on your phone.</p>
{part("r",395,16,"Song and look","Filled in from what is playing. Tap to pick another song, a playlist or the whole queue.",365,70,D)}
{part("l",460,14,"Six shapes","16:9 for YouTube, 9:16 for TikTok and Shorts, 1:1, 4:5, 4:3 and 21:9.",432,56,D)}
{part("l",570,14,"Up to 60 frames","24, 25, 30, 50 or 60 pictures a second.",542,56,D)}
{part("l",738,14,"More options","Ready settings for TikTok, Shorts, Feed, Square and YouTube, loudness tips, and the length.",716,46,D)}
{part("r",515,16,"720p, 1080p or 4K","Pick the size of the video.",487,56,D)}
{part("r",626,16,"As they played","Keep the picture you saw, or draw a new one each time.",598,56,D)}
{part("r",798,16,"Render","You can leave the app while it works. The MP4 lands in Movies/BeatRealms.",764,70,D)}''')
h+=page('record','take yellow',f'''<h2 class="at" id="record-h">Record the picture live</h2>
<p class="at lede">Hold a finger on the picture to start a recording with the sound. Everything you change while it runs is in the video. Recording needs {PRO}. Screenshots are free.</p>
<ol><li><h3>Start</h3>Hold the picture until the ring fills, or tap the red button.</li><li><h3>Play with it</h3>Change styles, turn the knobs or touch the picture.</li><li><h3>Stop and keep</h3>Tap the red button. The video goes to your phone. You can render it again later in 4K.</li></ol>
{cut("recording",0,850,"A recording running in full screen","at")}''')
h+=trio('beyond','sky','Show it on a TV or computer',f'The phone draws the picture and sends it to the bigger screen, with the sound. Cast and the browser use your own Wi-Fi. This needs {PRO}.',
[('TV','player',34,170,'Tap the Cast button and pick your TV. Works with Google Cast.'),('Computer','player-menu',90,350,'Tap Share to PC. Open the link in a browser, or scan the code.'),('Cable or wireless display','displays',150,330,'Plug in HDMI or USB-C, or connect a wireless display. It shows only the picture.')],'<a href="./tutorials.html#cast">How to connect, step by step</a>')
ev=''
for t,L in EVERYTHING:
    ev+=f'<section><h3>{t.replace("<em>Pro</em>",PRO)}</h3><ul>{"".join(f"<li>{amp(x).replace("<em>Pro</em>",PRO)}</li>" for x in L)}</ul></section>'
h+=page('everything','data white',f'''<h2 class="at" id="everything-h">Every feature in one list</h2>
<div class="at side"><label class="vh" for="find">Find a feature</label><input id="find" type="search" placeholder="Find a feature" autocomplete="off"><output aria-live="polite"></output><p>Lines with a crown need Pro, the one purchase. The rest is free.</p></div>
<div class="at lists">{ev}</div>''')
h+=page('included','table green',f'''<h2 class="at" id="included-h">What is free and what needs Pro</h2><p class="at lede">Pro is one purchase through Google Play, with no subscription. Neither version has ads. You can try Pro free for an hour. Videos made in that hour stop at one minute and have a watermark.</p>
<div class="tab" tabindex="0" aria-label="Table"><table><caption class="vh">What the free app and Pro include</caption><thead><tr><th scope="col"><span class="vh">Feature</span></th><th scope="col">Free</th><th scope="col">{PRO}</th></tr></thead><tbody>{"".join(f'<tr><th scope="row">{a}</th><td>{b}</td><td>{c}</td></tr>' for a,b,c in TABLE)}</tbody></table></div>''')
h+=page('faq','ask white',f'''<h2 class="at" id="faq-h">Questions and permissions</h2>{qa(FAQ+[("What does it ask permission for?","Each one only when you first need it. It never asks for your camera, location, contacts, phone, SMS or all files.</p><ul>"+"".join(f"<li><b>{a}</b>: {b}</li>" for a,b in PERMS)+"</ul><p>")],"q")}{FOOT}''')
h+=page('safety','plain yellow',f'''<h2 class="at" id="safety-h">Warning: the pictures can flash</h2>
<div class="at text"><p>A small number of people can have a seizure when they see flashing lights or patterns, even with no history of epilepsy.</p>
<p>The app limits how far and how fast its own effects change the brightness, and it follows Android’s “Remove animations” setting. It does not measure the finished picture, and it can’t make the visuals safe for everyone.</p>
<p><strong>If you or anyone watching is sensitive to flashing light, do not use the visuals. Stop at once if you feel unwell.</strong></p></div>
<div class="at foot"><p>Coming to Google Play for Android 13 and newer. BeatRealms 3D by Bear2Bear Creations. Google Play is a trademark of Google LLC.</p>{FOOT.replace(" at","")}</div>''')
h+=tail([('visuals','Overview'),('styles','Styles'),('auto','Auto'),('customize','Customize'),('player','Player'),('other-sound','Other sound'),('themes','Themes'),('studio','Studio'),('record','Record'),('beyond','Big screens'),('everything','Full list'),('included','Free and Pro'),('faq','Questions'),('safety','Flash warning')],'Features',PLAYJS)
open(OUT+'features.html','w').write(h.replace('<p></p>',''))
