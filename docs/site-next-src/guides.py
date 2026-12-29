h=head('Guides · BeatRealms 3D','Step-by-step guides for BeatRealms 3D on the app’s real screens: your first song, gestures, Customize, music videos, TV, lyrics and fixes.','tutorials','15 step-by-step guides on the app’s real screens.')+top('tutorials.html')
SHORT={'start':'First song','visuals':'Pick a style','gestures':'Gestures','customize':'Customize','auto':'Auto','studio':'Video','record':'Record','cast':'TV','themes':'Themes','library':'Library','other-apps':'Other apps','lyrics':'Lyrics','sound':'Sound','backup':'Backup','smooth':'Slow phone'}
TONE={**dict.fromkeys(['start','visuals','gestures','customize','auto'],'plate'),**dict.fromkeys(['studio','record','cast'],'sky'),**dict.fromkeys(['themes','library','other-apps','lyrics','sound'],'white'),**dict.fromkeys(['backup','smooth'],'plate')}
strip=lambda t:re.sub('<[^>]+>','',t)
idx=''.join(f'<li><a href="#{g[0]}">{g[2]}</a><span>{len(g[5])} steps{", needs Pro" if g[3] else ""}</span></li>' for g in GUIDES)
h+=page('guides','index yellow',f'''<h1 class="at" id="guides-h">15 step-by-step guides</h1>
<p class="at lede">Choose what you want to do. Tap a step, and the phone shows the real screen and where to press.</p>
<ol>{idx}<li><a href="#faq">Fix a problem</a><span>{len(FIXES)} answers</span></li></ol>
<p class="at note">The app has a tour of its own. Play it again any time in Settings › Backup, help &amp; about › Tutorials.</p>''')
for i,nav,t,need,lede,steps,note in GUIDES:
    ol=''
    for k,s in enumerate(steps):
        hand=len(s)>4; x,y=s[2],s[3]; src=s[1]; ring=x>0 and not hand
        g=f' data-hand="{s[4]}" data-then="{s[5]}"'+(f' data-to="{s[6]}"' if len(s)>6 else '') if hand else ''
        px,py=max(0,min(419-128,abs(x)*4.19-64)),max(0,min(920-58,y*9.2-29))
        bit=f'<span class="bit" aria-hidden="true" style="--x:{px:.0f};--y:{py:.0f}">{img(src)}</span>' if ring or src.startswith('theme-') else '<span class="bit none" aria-hidden="true"></span>'
        cs,cy,ch=(s[5],max(0,min(920-230,(s[6] if len(s)>6 else 50)*9.2-115)),230) if hand else (src,max(0,min(920-150,y*9.2-75)),150) if ring else (src,max(0,min(920-230,y*9.2-115)),230)
        ol+=f'<li>{cut(cs,cy,ch)}<button type="button" aria-pressed="{"true" if k==0 else "false"}" data-screen="{src}" data-x="{x}" data-y="{y}"{g} style="--x:{px:.0f};--y:{py:.0f}">{bit}<span>{amp(s[0])}</span></button></li>'
    s=steps[0]
    h+=page(i,f'steps {TONE[i]}',f'''<h2 class="at" id="{i}-h">{t}</h2>
<p class="at lede">{lede}{f" This needs {PRO}." if need else ""}</p>
<ol style="--s:{len(steps)}">{ol}</ol>
<p class="at note">{amp(note)}</p>
<svg class="wire2" aria-hidden="true"><path fill="none" stroke="#14181a" stroke-width="2"/><circle r="5" fill="#fff" stroke="#14181a" stroke-width="2"/></svg>
<div class="phone at"><div class="screen" style="--x:50;--y:50">{img(s[1],"The app’s screen for the chosen step")}<i class="ring"></i><i class="finger f1"></i><i class="finger f2"></i></div></div>''','<span id="wallpaper"></span>' if i=='themes' else '')
h+=page('faq','ask white',f'''<h2 class="at" id="faq-h">Fix a problem</h2>{qa(FIXES,"f")}{FOOT}''')
h+=tail([('guides','All')]+[(g[0],SHORT[g[0]]) for g in GUIDES]+[('faq','Fixes')],'Guides',PLAYJS)
open(OUT+'tutorials.html','w').write(h.replace('<p></p>',''))
