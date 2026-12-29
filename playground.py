from pathlib import Path
import base64,json,sys,wave,array,subprocess
def encode(p):return base64.b64encode(Path(p).read_bytes()).decode()
def clip(p):
 with wave.open(str(p)) as w:
  x=array.array('h',w.readframes(w.getnframes()))
 n=len(x)
 return [encode(p),[round(2+25*(max(map(abs,x[k*n//38:(k+1)*n//38]))/max(map(abs,x)))**.5) for k in range(38)]]
subprocess.run(['sips','-s','format','png','-z','160','160','MicHole.icns','--out','work/badge.png'],check=True)
pairs=[[n,t,*[clip(Path('Cues')/(n+s+'.wav')) for s in ['Mute','Unmute']]] for n,t in zip('Pebble Velvet Crystal Latch Drift Orbit Bamboo Spark Ripple Felt Voice'.split(),['Hollow pop','Soft glide','Glass chime','Switch click','Air sweep','Three pulses','Wood tap','Digital trill','Water drop','Low thump','“Off” and “On”'])]
Path(sys.argv[1]).write_text(Path('page.html').read_text().replace('__PAIRS__',json.dumps(pairs)).replace('__ICON__',encode('work/badge.png')))
