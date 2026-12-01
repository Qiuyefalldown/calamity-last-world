import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';

const entries={ambient:'The Tale of a Cruel World',desert:'Guardian of the Former Seas',slimegod:'Return to Slime',battle:'sanctuary',ravager:'Open Frenzy',polter:'Feral Amalgamation',dog:'Universal Collapse',calamitas:'Stained, Brutal Calamity'};
const inbox=path.resolve('music-inbox');
const destination=path.resolve('game/assets/music');
fs.mkdirSync(destination,{recursive:true});
const files=fs.readdirSync(inbox).filter(name=>/\.mp3$/i.test(name));
const manifest={provenance:'User-supplied local audio files; user reported downloading from NetEase Cloud Music.',tracks:{}};
for (const [context,title] of Object.entries(entries)) {
 const matches=files.filter(name=>name.toLowerCase().includes(title.toLowerCase()));
 if(matches.length!==1)throw Error(`Expected one MP3 for ${title}, found ${matches.length}`);
 const source=path.join(inbox,matches[0]);
 const bytes=fs.readFileSync(source);
 const target=path.join(destination,context+'.mp3');
 fs.writeFileSync(target,bytes);
 const sha256=crypto.createHash('sha256').update(bytes).digest('hex');
 manifest.tracks[context]={title,original_filename:matches[0],file:context+'.mp3',size:bytes.length,sha256};
 console.log(`${context}: ${title} (${Math.round(bytes.length/1048576*10)/10} MB)`);
}
fs.writeFileSync(path.join(destination,'sources.json'),JSON.stringify(manifest,null,2));
