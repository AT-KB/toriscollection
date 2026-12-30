const {chromium}=require('playwright');const fs=require('fs');
(async()=>{const b=await chromium.launch({args:['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader','--allow-file-access-from-files']});
const p=await b.newPage();p.on('console',m=>{if(!/ReadPixels|GPU stall/.test(m.text()))console.log('C',m.text().slice(0,400))});p.on('pageerror',e=>console.log('E',e.message.slice(0,400)));
await p.goto('file://'+__dirname+'/index.html');await p.waitForFunction('window.ready',null,{timeout:60000});
for(const j of JSON.parse(fs.readFileSync(process.argv[2]))){const d=await p.evaluate(o=>window.renderPlants(o),j);for(const k of['all','plant'])fs.writeFileSync(`${__dirname}/out/${j.name}_${k}.png`,Buffer.from(d[k].split(',')[1],'base64'));fs.writeFileSync(`${__dirname}/out/${j.name}.json`,JSON.stringify(d.info));console.log('ok',j.name,d.info.map(i=>i.kind+':'+i.n).join(' '));}
await b.close();})();
