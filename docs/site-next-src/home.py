h=head('BeatRealms 3D · Music player and 3D visualizer for Android','An Android music player that turns your songs into moving 3D pictures. 333 visual styles, a free music player, and music videos up to 4K with Pro.','','Play the music on your phone and watch it as moving 3D pictures.',
'''<meta name="claude:search" content="The website of BeatRealms 3D, a music player and 3D music visualizer for Android, laid out like a hi-fi owner's manual. Ten pages you swipe sideways with a radio tuning dial: what the app is, its four tabs, the free music player with every control named, all 333 visual styles on one wall, a loudspeaker whose parts you can mute, four knobs that bend a live 3D picture, music video shapes, TV and computer, free and Pro compared, and questions. Also known as: landing page, product site, horizontal scroll website.">
<script type="importmap">{"imports":{"three":"./vendor/three.module.min.js"}}</script>
''')+top('index.html',True)
# 1
h+=page('start','sleeve yellow',f'''<div class="at plate-pic">{live()}</div>
<p class="at tag"><span data-now>Neon City</span>, one of 333 styles, drawn live. The pictures are bright and can flash.</p>
<button class="key playhere" type="button" data-sound aria-pressed="false"><i aria-hidden="true"></i><span style="position:static;width:auto;height:auto;clip-path:none">Play the song</span></button>
{phone("player","The Player: a moving picture on top, the song and its controls below",False)}
<h1 class="at" id="start-h">A music player that turns your songs into moving 3D pictures</h1>
<div class="at does"><p>Plays the songs on your phone, with playlists, lyrics and a ten-band equalizer. The whole player is free. </p>
<p>Draws a 3D picture that moves with the drums, the notes and the drops while you listen. </p>
<p>Saves the song and the picture as a music video, with Pro. <span class="soon">Coming to Google Play for Android 13 and newer.</span></p></div>''')
# 2
TABS=[('Player','M8 5v14l11-7z','#player','player',372,'Play the song, see what comes next and set the sound.'),
('Library','M5 4v16M10 4v16M14.5 4.6l4.6 15','#player','library',0,'Find your tracks, albums, artists, playlists and folders.'),
('Looks','M2 12s3.6-6.5 10-6.5S22 12 22 12s-3.6 6.5-10 6.5S2 12 2 12zM12 9a3 3 0 100 6 3 3 0 000-6z','#styles','styles',300,'Pick a visual style and change it with knobs and sliders.'),
('Studio','M3 5h18v14H3zM10 9v6l5-3z','#video','studio',330,'Turn a song and a look into a video. Making videos needs Pro.')]
h+=page('inside','doors white',f'''<h2 class="at" id="inside-h">The app has four tabs</h2>
<p class="at lede">These four buttons sit at the bottom of every screen. Everything the app does is behind one of them.</p>
<ul class="at">{"".join(f'<li><a class="door" href="{l}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="{d}"/></svg>{n}</a><p>{t}</p>{cut(s,y,560,f"The top of the {n} tab")}</li>' for n,d,l,s,y,t in TABS)}</ul>''')
# 3
THEMES=[('geode','Geode'),('hifi','Hi-Fi'),('glass','Glass'),('vivid','Vivid'),('black','Luminous Black'),('calm','Calm')]
th=', '.join(f'<button class="pick" type="button" data-theme="{i}" aria-pressed="{"true" if k==0 else "false"}">{n}</button>' for k,(i,n) in enumerate(THEMES))
P='player'
h+=page('player','parts plate',f'''<h2 class="at" id="player-h">The whole music player is free</h2>
<div class="at shot">{img("player","The Player screen with its controls",False)}</div>
<p class="at also">Also free: playlists that fill themselves, crossfade, a sleep timer, playback speed, ReplayGain, lyrics that scroll in time, a home screen widget, Android Auto and bit-perfect sound to a USB DAC.</p>
{part("l",419,12,"Now playing, Up next, Sound","The song, the queue you can save as a playlist, and the ten-band equalizer.",385,60,P)}
{part("l",571,16,"Parts of the song","The bar names the part you are in. Here it is a verse.",522,70,P)}
{part("l",704,20,"Play, skip, shuffle and repeat",f"Try another theme: {th}.",640,112,P)}
{part("l",801,20,"Auto Director","Changes the picture where the song changes. Free for the first minute of each song, the rest with Pro.",764,62,P)}
{part("r",354,14,"Change the picture","The arrows step through the styles. The dice picks one for you.",320,60,P)}
{part("r",478,20,"Favourites","Tap the heart. Your favourites become a playlist by themselves.",442,62,P)}
{part("r",638,210,"A–B loop","Mark two points and the app repeats what is between them.",582,46,P,14)}
{part("r",801,20,f"Record {PRO}","Films the picture and the song while you play with it, until you stop.",764,62,P)}''')
# 4
tiles='';k=0
for f in FAM:
    for j,s in enumerate(f['styles']):
        a=s['at']; pos=f'--c:{a%24};--r:{a//24}' if a>=0 else ''
        tiles+=f'<li class="tile"><button type="button" tabindex="{0 if s["live"]=="black_hole" else -1}" class="{"free" if s["free"] else ""}{"" if a>=0 else " none"}" style="{pos}" data-f="{FAM.index(f)}" data-j="{j}"{f" data-live-id={chr(34)}{s["live"]}{chr(34)}" if s["live"] else ""} aria-label="{html.escape(s["n"])}"></button></li>'
fams=''.join(f'<button type="button" data-fam="{k}" data-slug="{f["slug"] if f["pic"] else ""}" aria-pressed="false">{f["name"]} {len(f["styles"])}</button>' for k,f in enumerate(FAM))
bh=[(FAM.index(f),j) for f in FAM for j,s in enumerate(f['styles']) if s['live']=='black_hole'][0]
print('styles',sum(len(f['styles']) for f in FAM),'black hole',bh)
h+=page('styles','wall black',f'''<ul class="all" aria-label="All 333 styles"><li class="card"><h2 id="styles-h">Choose from 333 visual styles</h2>
<div class="show"><div class="big">{live("1:1","black_hole")}<div class="pic" hidden></div></div>
<div class="info"><p class="name" aria-live="polite">Black Hole</p><p data-fam-of>Mixed family</p><p data-cost>{PRO}</p>
<p class="gap">A style is one kind of 3D picture. Ten are free, marked in white. With Pro you get them all.</p>
<p><button type="button" class="open-fams">Show the 26 families</button></p></div></div>
<div class="fams" hidden>{fams}<button type="button" class="close-fams" aria-pressed="false">Back</button></div></li>{tiles}</ul>''')
# 5: the loudspeaker. A cone per part of the song.
def cone(cx,cy,r,part,cap):
    ribs=''.join(f'<circle cx="{cx}" cy="{cy}" r="{r*q:.1f}" fill="none" stroke="#14181a" stroke-width="2"/>' for q in (.86,.74,.62))
    return f'<circle cx="{cx}" cy="{cy}" r="{r+9}" fill="#2b3234"/><g class="cone" data-cone="{part}" style="transform-origin:{cx}px {cy}px"><circle cx="{cx}" cy="{cy}" r="{r}" fill="#ee5a33" stroke="#f3f5f5" stroke-width="{3 if r>40 else 2}"/>{ribs}<circle cx="{cx}" cy="{cy}" r="{r*cap:.1f}" fill="#14181a"/></g>'
SPK=f'''<svg viewBox="0 0 280 728" aria-hidden="true"><rect width="280" height="728" fill="#14181a"/>{cone(140,72,34,"cymbals",.42)}{cone(140,196,62,"melody",.34)}{cone(140,352,72,"bass",.34)}{cone(140,572,118,"drums",.36)}{"".join(f'<circle cx="{x}" cy="{y}" r="5" fill="#2b3234"/>' for x in (18,262) for y in (18,710))}</svg>'''
NM=[('cymbals','Cymbals','the hi-hats',72,14+3.2),('melody','Melody','notes and chords',196,14),('bass','Bass','the low notes',352,14),('drums','Drums','kick and snare',572,14)]
R0={'cymbals':43,'melody':71,'bass':81,'drums':127}
nm=''.join(f'<button type="button" role="switch" aria-checked="true" data-stem="{i}" style="--y:{y/7.28:.2f};--w:{(280+42-140-R0[i])/10:g}rem;--k:{(140-R0[i])/10:g}rem;padding-left:{(140+R0[i])/10:g}rem"><span><b>{n}</b><small>{t}</small></span></button>' for i,n,t,y,_ in NM)
h+=page('listens','hear red',f'''<h2 class="at" id="listens-h">Every drum, note and drop moves the picture</h2>
<p class="at lede">The app listens to each part of the sound: loudness, bass and treble, the drums, the notes and chords, the build-ups and the drops. In silence the picture rests. Tap a name to take that part out of the song and see what stops.</p>
<div class="at box3d">{SPK}</div><div class="at names" role="group" aria-label="Parts of the song">{nm}</div>
<div class="at pic">{live(still="flame_star")}<p class="at tag" data-status aria-live="polite">Flame Star, live</p></div>
<div class="at director"><button class="switch" type="button" role="switch" aria-checked="false" data-director><span>Auto Director</span><i aria-hidden="true"></i></button><p>Turn it on and the app studies the whole song first. Then it changes the style and the camera when a new part begins. Free for the first minute of each song. {PRO} covers the whole song.</p></div>''')
# 6
import math
ticks=''.join(f'<path d="M{88+80*math.sin(t):.1f} {88-80*math.cos(t):.1f}L{88+(88 if k%5 else 88)*math.sin(t):.1f} {88-88*math.cos(t):.1f}" stroke="#14181a" stroke-width="{4 if k==5 else 2}"/>' for k in range(11) for t in [math.radians(-135+27*k)])
KN=[('shape','Shape','mirrored tiles','warped and twisted'),('motion','Motion','slow','fast and spinning'),('colour','Colour','cool and dim','warm and bright'),('depth','Depth','close','wide and deep')]
kn=''.join(f'<div class="knob" role="slider" tabindex="0" aria-label="{n}" aria-valuemin="-100" aria-valuemax="100" aria-valuenow="0" aria-valuetext="centre" data-knob="{i}"><div class="face"><svg viewBox="0 0 176 176" aria-hidden="true">{ticks}<circle cx="88" cy="88" r="68" fill="#14181a"/><circle cx="88" cy="88" r="54" fill="#2b3234"/><g class="hand"><path d="M88 24V58" stroke="#f3f5f5" stroke-width="6"/></g></svg></div>{n}<span aria-hidden="true"><i>{a}</i><i>{b}</i></span></div>' for i,n,a,b in KN)
h+=page('customize','panel plate',f'''<h2 class="at" id="customize-h">Change any style with four knobs</h2>
<p class="at lede">Each knob changes many things at once. Turn them here and watch the live picture. In the app these four are free.</p>
<div class="at knobs">{kn}</div>
<p class="at behind">Behind them are ten tabs with finer controls: Quick knobs, Colour, Music, Shape, Motion, Effects, Camera, Dive, Liquid and Expert. You choose what moves on a kick, a note or a drop, then save the result as a preset or share it. The basic controls are free. {PRO} opens every control and lets you build your own knobs. <button type="button" data-centre>Put the knobs back</button></p>
<div class="at pic">{live(still="opal_ribbon")}</div>''')
# 7
SH=[('16:9',16/9,'YouTube, TV'),('9:16',9/16,'TikTok, Shorts'),('1:1',1,'Square post'),('4:5',.8,'Feed'),('4:3',4/3,'Tablet'),('21:9',21/9,'Cinema')]
row=''.join(f'<li><button type="button" style="--r:{r:.4f}" data-ratio="{r:.4f}" aria-pressed="{"true" if k==0 else "false"}" aria-label="{n}, {t}">{live(still="terra_volcano",extra=" data-frame")}</button><p aria-hidden="true"><b>{n}</b>{t}</p></li>' for k,(n,r,t) in enumerate(SH))
SPEC=[('Size','720p, 1080p, 4K'),('Frames a second','24, 25, 30, 50, 60'),('Format','MP4, H.264 or HEVC'),('Length','Whole song, one part or a loop'),('In one go','A queue or a playlist'),('Saved in','Movies on your phone')]
spec=f'<table class="spec flip"><thead><tr>{"".join(f"<th scope=col>{a}</th>" for a,_ in SPEC)}</tr></thead><tbody><tr>{"".join(f"<td data-h={chr(34)}{a}{chr(34)}>{b}</td>" for a,b in SPEC)}</tr></tbody></table>'
h+=page('video','contact black',f'''<div class="at big" style="--r:1.7778">{live(still="terra_volcano",extra=" data-frame")}</div>
<div class="at words"><h2 id="video-h">Make a music video on your phone</h2>
<p>Pick a song, a style and a shape, then tap Render. The phone makes the video itself, so nothing is uploaded.</p>
<p>You can also record live while you change the picture with your fingers.</p>
<p>{PRO} makes videos. In the free one-hour trial they stop at one minute and have a watermark.</p></div>
<ul class="at row">{row}</ul>
{spec}''')
# 8
WAY=[('tv','TV','player',18,120,'Tap the Cast button on the Player and pick your TV. It works with Google Cast, on your own Wi-Fi.'),('pc','Computer','player-menu',190,120,'Open the menu and tap Share to PC. Open the link in a browser on the same Wi-Fi, or scan the code.'),('wire','Cable','displays',330,120,'Plug in HDMI or USB-C, or use a wireless display. The big screen shows only the picture.')]
h+=page('screens','out sky',f'''<h2 class="at" id="screens-h">Show it on your TV or computer</h2>
<div class="at lede"><p>The phone draws the picture and sends it to the bigger screen, with the sound.</p><p>Big screens need {PRO}. A small floating window on the phone itself is free.</p></div>
<div class="at ways" role="group" aria-label="Ways to connect">{"".join(f'<button class="box" type="button" data-way="{i}" aria-pressed="{"true" if k==0 else "false"}">{n}</button>' for k,(i,n,*_) in enumerate(WAY))}</div>
<div class="at press">{"".join(f'<div data-press="{i}"{"" if k==0 else " hidden"}>{cut(s,y,b,"The button to press in the app")}<p>{t} <a href="./tutorials.html#cast">Full steps</a></p></div>' for k,(i,n,s,y,b,t) in enumerate(WAY))}</div>
<div class="stage"><i class="wire w1"></i><i class="wire w2 on"></i><i class="wire w3 on"></i><i class="wire w4"></i>
<div class="dev tv">{live(still="black_hole",extra=" data-frame")}</div><div class="dev lap off">{live(still="black_hole",extra=" data-frame")}</div><div class="dev ph">{live(still="black_hole",extra=" data-frame")}</div></div>''')
# 9
ADD=[('The whole music player',None),('All six themes',None),('Ten visual styles','All 333 styles'),('Quick knobs and basic controls','Every control, and knobs you build yourself'),('Auto Director for the first minute','Auto Director for the whole song'),('Following another app or the microphone',None),('Screenshots','Music videos up to 4K at 60, no watermark'),('No ads','Live recording'),('No account needed','TV, computer and cable screens'),]
EXT=('Ten v','Quick','Auto ')
free=''.join(f'<li{" class=ext" if a[:5] in EXT else ""}>{a}</li>' for a,_ in ADD)
pro=''
for a,b in ADD:
    pro+=f'<li{" class=ext" if b and a[:5] in ("Ten v","Quick","Auto ") else ""}{"" if b else " aria-hidden=true class=gap"}>{b or ""}</li>'
h+=page('pro','adds green',f'''<div class="at free"><h2 id="pro-h">Free</h2><ul>{free}</ul></div>
<div class="at sheet-pro"><h2>Pro adds</h2><ul>{pro}</ul><p class="once">Pro is one purchase through Google Play. There is no subscription, and the free app keeps working for as long as you like. You can try all of Pro free for one hour first. <a href="./features.html#included">Compare every feature</a></p></div>''')
# 10
Q=[('What happens to my music and my data?','Your music stays on your phone. You do not need an account, and we do not track what you do. The app studies the sound on the phone and never sends it anywhere. It never asks for your camera, contacts or location.'),
('What is BeatRealms 3D?','An Android app with a music player, 3D pictures that follow the music, and a studio that saves both as a music video.'),
('Which music can it play?','The audio files stored on your phone. It cannot open songs inside a streaming app. The picture can follow another app while it plays, if that app allows it, or follow the microphone.'),
('Does it need the internet?','Playing music, the visuals and making videos all work offline. The internet is used to check a Pro purchase and for the optional sign-in in versions that offer it. Showing the picture on a TV or computer uses your own Wi-Fi.'),
('Is Pro a subscription?','No. You pay once, through Google Play. You can try Pro for an hour first. Videos made in that hour stop at one minute and have a watermark.'),
('Can I make a video for free?','You can during the one-hour trial, up to one minute with a watermark. After that, videos need Pro. Screenshots are always free.'),
('Where are my videos saved?','In Movies/BeatRealms on your phone, or in a folder you choose. They leave the phone only if you share them.'),
('How do I move to a new phone?','Save a backup in Settings and open it on the new phone. It holds your settings, presets, playlists, favourites and history. Copy your music files over yourself.'),
('Which phones and languages?','Phones with Android 13 or newer. The top video sizes and frame rates depend on the phone. The app comes in 7 languages.'),
('Where do I learn how to use it?','The app has a short tour that points at its real buttons. This site has <a href="./tutorials.html">15 step-by-step guides</a>.'),
('Is it safe with photosensitive epilepsy?','No. The pictures are bright and fast, and they can flash. The app limits how far and how fast its own effects change the brightness, but it cannot make them safe for everyone. If you or anyone watching is sensitive to flashing light, do not use the visuals. Stop at once if you feel unwell.')]
h+=page('questions','ask white',f'''<h2 class="at" id="questions-h">Your music stays on your phone</h2>{qa(Q,"q")}{FOOT}''')
h+=tail([('start','Start'),('inside','Inside'),('player','Player'),('styles','Styles'),('listens','Listens'),('customize','Customize'),('video','Video'),('screens','Big screens'),('pro','Free and Pro'),('questions','Questions')],'Pages',PLAYJS+'\n<script type="module" src="./js/live.js"></script>')
open(OUT+'index.html','w').write(h)
