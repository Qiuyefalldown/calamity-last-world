import fs from 'node:fs';
import path from 'node:path';
const root = path.resolve('third_party/wiki-references');
fs.mkdirSync(root, {recursive:true});
const groups = {
 'terraria.wiki.gg': {slime:'Blue Slime',baby:'Slimeling',zombie:'Zombie',eye:'Demon Eye',turtle:'Giant Tortoise',mushroom:'Glowing Mushroom',skeleton:'Skeleton',hornet:'Hornet',heal:'Healing Potion',bolt:'Water Bolt',granite:'Granite Elemental',spider:'Wall Creeper',imp:'Fire Imp',flinx:'Snow Flinx',crab:'Crab',pixie:'Pixie',crystal:'Crystal Shard',recall:'Magic Mirror',net:'Bug Net',shield:'Cobalt Shield',flare:'Flower of Fire',spore:'Jungle Spores',wall:'Wall of Flesh'},
 'calamitymod.wiki.gg': {wulfrum:'Wulfrum Rover',desert:'Desert Scourge',slimegod:'Slime God Core',slimegod_crimulan:'Crimulan Paladin',slimegod_ebonian:'Ebonian Paladin',ravager:'Ravager',polter:'Polterghast',dog:'The Devourer of Gods',exo:'Exo Mechs',calamitas:'Supreme Witch, Calamitas',drone:'Wulfrum Drone',battery:'Wulfrum Battery',earth_elemental:'Earth Elemental',cloud_elemental:'Cloud Elemental',anahita:'Anahita',brimstone_elemental:'Brimstone Elemental',rare_sand_elemental:'Rare Sand Elemental (buff) (1.3.4.101)',sand_elemental_minion:'Sand Elemental (minion)',token_cataclysm:'Cataclysm',token_catastrophe:'Catastrophe'}
};
const manifestPath=path.join(root,'sources.json');
const manifest = fs.existsSync(manifestPath)?JSON.parse(fs.readFileSync(manifestPath,'utf8')):{};
for (const [host,entries] of Object.entries(groups)) {
 if (process.argv[2] && !host.includes(process.argv[2])) continue;
 const titles = Object.values(entries).map(name=>'File:'+name+'.png').join('|');
 const api = `https://${host}/api.php?` + new URLSearchParams({action:'query',titles,prop:'imageinfo',iiprop:'url|size',format:'json'});
 const response = await fetch(api,{signal:AbortSignal.timeout(20000)});
 if (!response.ok) throw Error(`${host} ${response.status}`);
 const pages = Object.values((await response.json()).query.pages);
 for (const [id,name] of Object.entries(entries)) {
  const page = pages.find(value=>value.title===`File:${name}.png`);
  const info = page?.imageinfo?.[0];
  if (!info) { console.log(`Missing reference: ${id} (${name})`); continue; }
  const destination = path.join(root,id+'.png');
  if (!fs.existsSync(destination) || manifest[id]?.url !== info.url) {
   await new Promise(resolve=>setTimeout(resolve,6500));
   const image = await fetch(info.url,{signal:AbortSignal.timeout(20000)});
   if (!image.ok) { console.log(`Image fetch failed ${id}: ${image.status}, retry after ${image.headers.get('retry-after')||'server backoff'}`); if(image.status===429)break;continue; }
   fs.writeFileSync(destination,Buffer.from(await image.arrayBuffer()));
  }
  manifest[id]={file:id+'.png',source:info.descriptionurl,url:info.url,width:info.width,height:info.height};
  fs.writeFileSync(manifestPath,JSON.stringify(manifest,null,2));
  console.log(`${id}: ${info.width}x${info.height}`);
 }
}
fs.writeFileSync(path.join(root,'sources.json'),JSON.stringify(manifest,null,2));
console.log(`Saved ${Object.keys(manifest).length} Wiki style references.`);
