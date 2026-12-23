# Writes site-next/features.html and tutorials.html from content.py: python3 docs/site-next-src/build.py
import json,os,re,html,sys
sys.path.insert(0,os.path.dirname(__file__)); from content import *
S=os.path.dirname(os.path.abspath(__file__))+'/'; OUT=S+'../site-next/'
FAM=json.load(open(S+'families.json'))
def head(title,desc,url):
    return f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="https://beatrealms3d.pages.dev/{url}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:type" content="website">
<meta property="og:url" content="https://beatrealms3d.pages.dev/{url}">
<meta property="og:image" content="https://beatrealms3d.pages.dev/assets/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#0d0a26">
<link rel="icon" type="image/png" href="./assets/icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Barlow+Semi+Condensed:wght@500;600&amp;display=swap">
<link rel="stylesheet" href="./css/deck.css">
<noscript><style>.step,.pickers,.hand,.ring{{display:none!important}}.wall[hidden]{{display:grid!important}}</style></noscript>
</head>
<body>
<a class="skip" href="#pages">Skip to content</a>
'''
def top(here):
    a=lambda f,n:f'<a href="./{f}"{" aria-current=\"page\"" if f==here else ""}>{n}</a>'
    return f'''<header class="top">
  <a class="brand" href="./index.html"><img src="./assets/wordmark.svg" width="130" height="52" alt="BeatRealms 3D home"></a>
  <nav class="links" aria-label="Site">{a("features.html","Features")}{a("tutorials.html","Guides")}</nav>
</header>
<main class="scroller" id="pages">
'''
ARR=lambda d:f'<svg viewBox="0 0 16 16" width="16" height="16" aria-hidden="true" focusable="false"><path d="M{"10 3L5 8l5 5" if d<0 else "6 3l5 5-5 5"}" fill="none" stroke="currentColor" stroke-width="1.8"/></svg>'
def tail(names,label):
    li=''.join(f'<li><a href="#{i}">{n}</a></li>' for i,n in names)
    return f'''
</main>
<nav class="rail" aria-label="{label}"><ol>{li}</ol></nav>
<button class="step step-prev" type="button" aria-label="Previous page">{ARR(-1)}</button>
<button class="step step-next" type="button" aria-label="Next page">{ARR(1)}</button>
<script type="module" src="./js/deck.js"></script>
</body>
</html>
'''
def phone(src,alt='',x=50,y=50,ring=False,lazy=True,cls=''):
    return f'<figure class="phone {cls}" style="--x:{x};--y:{y}"><div class="glass"><div class="film"><img src="./assets/screens/{src}.webp" width="419" height="920" alt="{html.escape(alt)}"{" loading=\"lazy\"" if lazy else ""}>{"<i class=\"ring\"></i><i class=\"hand\"><b></b><b></b></i>" if ring else ""}</div></div></figure>'
def panel(i,cls,body,inner=''):
    return f'\n<section class="page {cls}" id="{i}" aria-labelledby="{i}-h" tabindex="-1">{inner}<div class="sheet">\n{body}\n</div></section>\n'
def picker(items,label):
    b=''.join(f'<button type="button" aria-pressed="{"true" if k==0 else "false"}" data-screen="{s}" data-x="{x}" data-y="{y}" data-say="{html.escape(t)}">{n}</button>' for k,(n,s,x,y,t) in enumerate(items))
    return f'<div class="pickers" role="group" aria-label="{label}">{b}</div><p class="said" aria-live="polite">{items[0][4]}</p>'
FOOT='<p class="foot"><a href="./index.html">Home</a> <a href="./features.html">Features</a> <a href="./tutorials.html">Guides</a> <a href="./privacy-policy.html">Privacy policy</a> <a href="./delete-account.html">Delete my data</a> <a href="mailto:tt.i.bogers@gmail.com">Contact</a></p>'

# ---------------------------------------------------------------- guides
strip=lambda t:re.sub('<[^>]+>','',t)
h=head('Guides · BeatRealms 3D','Step-by-step guides for BeatRealms 3D on the app’s real screens: your first song, gestures, Customize, music videos, TV, lyrics and fixes.','tutorials')+top('tutorials.html')
idx=''.join(f'<li><a href="#{g[0]}">{g[1]}</a></li>' for g in GUIDES)
h+=panel('guides','cover blue',f'''<div class="words"><h1 id="guides-h">Fifteen short guides.</h1>
<p class="lede">On the app’s real screens. Pick one, or swipe through them all. Tap a step and the phone shows you where to press.</p>
<ol class="index">{idx}<li><a href="#faq">Fix a problem</a></li></ol>
<p class="note">The app has a tour of its own. Play it again any time in Settings › Backup, help &amp; about › Tutorials.</p></div>
<div class="fan">{phone("player","The Player",lazy=False)}{phone("styles","The Looks page",lazy=False)}{phone("studio","The Studio page",lazy=False)}</div>''')
TONE=['ink','plum','teal','blue','ember']
for n,(i,nav,t,need,lede,steps,note) in enumerate(GUIDES):
    ol=''
    for k,s in enumerate(steps):
        g=f' data-hand="{s[4]}" data-then="{s[5]}"'+(f' data-to="{s[6]}"' if len(s)>6 else '') if len(s)>4 else ''
        ol+=f'<li><button type="button" class="do" aria-pressed="{"true" if k==0 else "false"}" data-screen="{s[1]}" data-x="{s[2]}" data-y="{s[3]}"{g}><span>{s[0].replace(" & "," &amp; ")}</span></button></li>'
    s=steps[0]; anchor='<span id="wallpaper"></span>' if i=='themes' else ''
    h+=panel(i,f'guide {TONE[n%5]}',f'''<div class="words"><h2 id="{i}-h">{t}</h2>
<p class="lede">{lede}{" <strong>"+need+".</strong>" if need else ""}</p>
<ol class="steps">{ol}</ol>
<p class="note">{note.replace(" & "," &amp; ")}</p></div>
{phone(s[1],"The app’s screen for the chosen step",s[2],s[3],True)}''',anchor)
det=lambda L,g:'<div class="asks">'+''.join(f'<details name="{g}"><summary>{q}<i></i></summary><p>{a.replace(" & "," &amp; ")}</p></details>' for q,a in L)+'</div>'
h+=panel('faq','two ivory',f'''<div class="words"><h2 id="faq-h">Fix a problem</h2><p class="lede">The things people ask most. What the app asks permission for is on the <a href="./features.html#faq">features page</a>.</p>{FOOT}</div>{det(FIXES,"fix")}''')
h+=tail([('guides','All guides')]+[(g[0],g[1]) for g in GUIDES]+[('faq','Fixes')],'Guides')
open(OUT+'tutorials.html','w').write(h)

# ---------------------------------------------------------------- features
h=head('Features · BeatRealms 3D','Everything BeatRealms 3D does: 333 visual styles that follow your music, a full music player, music videos up to 4K, TV and computer, and what is free.','features')+top('features.html')
h+=panel('visuals','cover blue',f'''<div class="words"><h1 id="visuals-h">It hears the song, not just the volume.</h1>
<p class="lede">The picture moves with what is in the music, as it plays. When the music stops, the picture comes to rest.</p>
<dl class="hears"><dt>Sound</dt><dd>loudness, bass, mids, treble</dd><dt>Drums</dt><dd>kick, snare, hats</dd><dt>Music</dt><dd>notes, chords, the key</dd><dt>Song</dt><dd>build-ups and drops</dd></dl>
<p class="note"><a href="./index.html#hear">Mute the drums and see what stops</a></p></div>
<div class="fan">{phone("full-screen","A visual in full screen",lazy=False)}{phone("full-screen-2","Another style in full screen",lazy=False)}{phone("swipe","A third style in full screen",lazy=False)}</div>''')
# styles wall
cols=6
def tile(f,k,l,free):
    f_=FAMI[f]
    if not f_['pic']: return f'<li class="tile bare"><span>{html.escape(l)}</span></li>'
    rows=-(-len(f_['styles'])//cols)
    r,c=divmod(k,cols)
    return f'<li class="tile"{" data-free" if free else ""} style="--s:url(../assets/styles/{f_["slug"]}.webp);--c:{c};--r:{r};--n:{rows}"><span>{html.escape(l)}</span></li>'
FAMI={f['name']:f for f in FAM}
walls=[('Free',[(f['name'],k,s[0],1) for f in FAM for k,s in enumerate(f['styles']) if s[1]])]+[(f['name'],[(f['name'],k,s[0],s[1]) for k,s in enumerate(f['styles'])]) for f in FAM]
print('free',[x[2] for x in walls[0][1]],sum(len(w[1]) for w in walls[1:]))
fb=''.join(f'<button type="button" aria-pressed="{"true" if k==0 else "false"}" data-wall="w{k}">{n}</button>' for k,(n,_) in enumerate(walls))
wl=''.join(f'<ul class="wall" id="w{k}" aria-label="{n}"{"" if k==0 else " hidden"}>{"".join(tile(*t) for t in ts)}</ul>' for k,(n,ts) in enumerate(walls))
h+=panel('styles','styles black',f'''<div class="words"><h2 id="styles-h">333 worlds. Look round.</h2>
<p class="lede">Twenty-six families, and more than 700 built-in presets on top. These are pictures from the app itself.</p>
<div class="pickers fams" role="group" aria-label="Families">{fb}</div></div><div class="walls">{wl}</div>''')
h+=panel('auto','guide plum',f'''<div class="words"><h2 id="auto-h">A director that knows your song.</h2>
<p class="lede">Auto Director listens to the whole track first. Then it changes the style, the camera and the motion where the music changes. You decide what it may touch.</p>
{picker([("Turn it on","player",47,87,"One switch on the Player."),("It learns","player-learning",29.5,87,"It reads the song before it starts to direct."),("Set the rules","auto-settings",50,35,"Choose what it may change, how fast and how far."),],"Auto Director")}
<p class="note">Free for the first minute of each song. The whole song with Pro.</p></div>{phone("player","Auto Director in the app",47,87,True)}''')
h+=panel('customize','guide ivory',f'''<div class="words"><h2 id="customize-h">Start with one knob. Go ten tabs deep.</h2>
<p class="lede">Everything you change can be saved, shared and undone.</p>
{picker([("Quick knobs","knobs",50,50,"Shape, Motion, Colour and Depth each move the whole look."),("On the picture","quick-knobs",50,17,"Swipe down in full screen and turn them while you watch."),("Shape","customize-shape",50,58,"One of ten tabs. A control this style can’t use stays out of the way."),("Music","customize-music",50,84,"Choose what moves on a kick, a note or a drop."),("Presets","presets",50,50,"Save a look, share it, or start from one of 700.")],"Customize")}
<p class="note">Free: the quick knobs and the basic controls. Pro: all of it, and knobs you make yourself.</p></div>{phone("knobs","Customize in the app",50,50,True,cls="quiet")}''')
h+=panel('player','guide teal',f'''<div class="words"><h2 id="player-h">A real music player first.</h2>
<p class="lede">For the songs on your phone. All of it is free.</p>
{picker([("Player","player",50,72,"The song’s parts on the bar, an A–B loop, shuffle and repeat."),("Queue","up-next",50,55,"Up next, and one tap to keep it as a playlist."),("Library","library",50,20,"Tracks, albums, artists, folders, and a finder for duplicates."),("Playlists","playlists",50,20,"Smart playlists that fill themselves. Import M3U, PLS and XSPF."),("Sound","sound-band",50,72,"Ten bands, six presets, bass boost and loudness."),("Timer","playback",50,56,"Sleep timer, crossfade, fades and speed.")],"The player")}
<p class="note">Also: timed lyrics, ReplayGain, a home screen widget, Android Auto, and bit-perfect sound to a USB DAC.</p></div>{phone("player","The player in the app",50,72,True,cls="quiet")}''')
T=[('geode','Geode','cut crystal'),('hifi','Hi-Fi','brass and leather'),('glass','Glass','clear panes'),('vivid','Vivid','violet and pink'),('black','Luminous Black','drawn in light'),('calm','Calm','flat and soft')]
h+=panel('themes','themes warm',f'''<div class="words"><h2 id="themes-h">Six ways to dress it.</h2><p class="lede">They change the whole app, not only its colours. All six are free.</p></div>
<div class="row">{"".join(f'<div>{phone("theme-"+i,n+" theme",50,72)}<p><b>{n}</b>{d}</p></div>' for i,n,d in T)}</div>''')
R=[('16:9','YouTube, a TV',16,9),('9:16','TikTok, Shorts',9,16),('1:1','a square post',1,1),('4:5','a feed',4,5),('4:3','a tablet',4,3),('21:9','a cinema',21,9)]
h+=panel('studio','studio black',f'''<div class="words"><h2 id="studio-h">Your song, as a music video.</h2>
<p class="lede">Rendered on the phone, so nothing is uploaded. One song, a part, a seamless loop, or a whole playlist in one go. <strong>Needs Pro.</strong></p></div>
<ul class="frames">{"".join(f'<li style="--w:{w};--h:{t}"><i></i><p><b>{r}</b> {d}</p></li>' for r,d,w,t in R)}</ul>
<dl class="spec"><div><dt>Size</dt><dd>720p, 1080p, 4K</dd></div><div><dt>Frames a second</dt><dd>24, 25, 30, 50, 60</dd></div><div><dt>Format</dt><dd>MP4, H.264 or HEVC</dd></div><div><dt>Saved in</dt><dd>Movies/BeatRealms</dd></div></dl>''')
h+=panel('record','guide red',f'''<div class="words"><h2 id="record-h">Perform it. Keep it.</h2>
<p class="lede">Hold the picture and it records what you see and hear, until you stop. Change styles, turn knobs, touch it. <strong>Needs Pro.</strong></p>
{picker([("Start","full-screen",50,88,"The red button, or hold the picture."),("Perform","recording",-12,45,"Everything you do ends up in the video."),("Keep","record-save",50,74,"Your videos library, or a folder you choose. Render it again later in 4K.")],"Record")}
<p class="note">Screenshots are free.</p></div>{phone("full-screen","Recording in the app",50,88,True)}''')
h+=panel('beyond','beyond violet',f'''<div class="words"><h2 id="beyond-h">Bigger than your phone.</h2>
<p class="lede">The phone draws the picture and sends it, with the sound. <strong>Needs Pro.</strong></p>
<dl class="hears"><dt>TV</dt><dd>over Google Cast</dd><dt>Computer</dt><dd>in a browser, by link or code</dd><dt>Cable</dt><dd>HDMI or USB-C</dd><dt>Wireless</dt><dd>any wireless display</dd></dl>
<p class="note"><a href="./tutorials.html#cast">How to connect</a></p></div>
<div class="room" aria-hidden="true"><div class="tv"><i></i></div><div class="lap"><i></i></div>{phone("full-screen-2")}</div>''')
h+=panel('everything','long ivory',f'''<div class="words"><h2 id="everything-h">The full run-down.</h2><p class="lede">Anything marked <em>Pro</em> needs the one purchase. The rest is free.</p></div>
<div class="lists">{"".join(f'<section><h3>{t}</h3><ul>{"".join(f"<li>{x}</li>" for x in L)}</ul></section>' for t,L in EVERYTHING)}</div>''')
h+=panel('included','long blue',f'''<div class="words"><h2 id="included-h">Free and Pro.</h2><p class="lede">Pay once. No subscription, no ads in either. Try all of Pro for an hour first; videos made in that hour stop at one minute and carry a watermark.</p></div>
<table><caption class="vh">What the free app and Pro include</caption><thead><tr><th scope="col"><span class="vh">Feature</span></th><th scope="col">Free</th><th scope="col">Pro</th></tr></thead><tbody>{"".join(f'<tr><th scope="row">{a}</th><td>{b}</td><td>{c}</td></tr>' for a,b,c in TABLE)}</tbody></table>''')
h+=panel('faq','two plum',f'''<div class="words"><h2 id="faq-h">Questions.</h2><p class="lede">And what the app asks permission for, each one only when you first need it.</p>
<p class="note">It never asks for your camera, location, contacts, phone, SMS or all files.</p></div>{det(FAQ+[("What does it ask permission for?","</p><ul>"+"".join(f"<li><b>{a}</b>: {b}</li>" for a,b in PERMS)+"</ul><p>")],"q")}''')
h+=panel('safety','safety black',f'''<div class="words"><h2 id="safety-h">Bright, fast, and it can flash.</h2>
<p class="lede">A small number of people can have a seizure when they see flashing lights or patterns, even with no history of epilepsy.</p>
<p class="lede">The app limits how far and how fast its own effects change the brightness, and it follows Android’s “Remove animations” setting. It does not measure the finished picture, and it can’t make the visuals safe for everyone.</p>
<p class="lede"><strong>If you or anyone watching is sensitive to flashing light, do not use the visuals. Stop at once if you feel unwell.</strong></p>
<p class="soon">Coming to Google Play for Android 13 and newer.</p>{FOOT}
<p class="fine">BeatRealms 3D by Bear2Bear Creations. Google Play is a trademark of Google LLC.</p></div>''')
h+=tail([('visuals','Listens'),('styles','Styles'),('auto','Auto Director'),('customize','Customize'),('player','Player'),('themes','Themes'),('studio','Studio'),('record','Record'),('beyond','Big screens'),('everything','Everything'),('included','Free and Pro'),('faq','Questions'),('safety','Safety')],'Features')
h=h.replace('<p></p>','')
open(OUT+'features.html','w').write(h)
