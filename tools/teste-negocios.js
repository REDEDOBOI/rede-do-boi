// Teste da Rede de Negócios no modo demonstração (config.js vazio): cd public && python3 -m http.server 8080; depois: cd tools && node teste-negocios.js
const { chromium, devices } = require('playwright');
(async () => {
  const b = await chromium.launch(); const ctx = await b.newContext({ ...devices['iPhone 13'], deviceScaleFactor: 1 }); const p = await ctx.newPage();
  const erros = []; p.on('console', m => { if (m.type() === 'error') erros.push(m.text()); }); p.on('pageerror', e => erros.push('PAGEERROR ' + e.message));
  const shot = n => p.screenshot({ path: `shots/neg-${n}.png`, fullPage: false });
  const full = n => p.evaluate(() => document.getElementById('app').scrollHeight).then(h => p.setViewportSize({ width: 390, height: Math.max(844, h) })).then(() => p.screenshot({ path: `shots/neg-${n}.png` })).then(() => p.setViewportSize({ width: 390, height: 844 }));
  await p.addInitScript(() => { try { localStorage.setItem('rdb-inst-guia', '1'); localStorage.setItem('rdb-inst-dentro', '1'); } catch (e) {} });
  await p.goto('http://localhost:8080/'); await p.waitForSelector('#f-login');
  await p.fill('#l-fone', '(97) 98888-1111'); await p.click('#f-login button'); await p.waitForSelector('.home-grid'); await p.waitForTimeout(300); await shot('01-inicio');
  await p.click('[data-a=vantagens]'); await p.click('[data-aclube=parceiros]'); await shot('02-clube-parceiros'); await p.click('[data-a=voltar]');
  await p.click('[data-a=negocios]'); await p.waitForSelector('[data-aneg]'); await shot('03-negocios');
  await p.click('[data-aneg=meus]'); await shot('04-meus');
  await p.click('[data-a=novoNegocio]'); await p.waitForSelector('#f-neg'); await full('05-form-vazio');
  // tentar sem aceite
  await p.selectOption('#ng-catf', 'Trator'); await p.fill('#ng-tit', 'Trator Valtra BM 100'); await p.fill('#ng-desc', 'Ano 2012, 4x4, 6.000 horas, pneus bons, revisado.');
  await p.selectOption('#ng-est', 'usado_bom'); await p.fill('#ng-val', '120000');
  await p.setInputFiles('#ng-file', ['FOTO_TOURO.jpg', 'FOTO_TOURO.jpg']); await p.waitForSelector('#ng-media img');
  console.log('fotos:', await p.locator('#ng-media img').count(), 'titulo mantido:', await p.inputValue('#ng-tit'));
  await p.click('[data-nprop="0"]'); await p.fill('#ng-dono', 'Pedro Alves');
  await p.click('#f-neg button[type=submit]'); console.log('toast sem aceite:', await p.textContent('#toast'));
  await p.check('#ng-aceite'); await full('06-form-cheio');
  await p.click('#f-neg button[type=submit]'); await p.waitForSelector('.modal'); console.log('modal:', await p.textContent('.modal .big')); await shot('07-enviado'); await p.click('#m-ok');
  await full('08-meu-anuncio');
  await p.click('[data-a=voltar]'); await p.click('[data-aneg=venda]'); console.log('à venda (João, antes):', await p.locator('.neg-c').count());
  // admin
  await p.evaluate(() => window.__rdb.api.sair()); await p.reload(); await p.waitForSelector('#f-login');
  await p.fill('#l-fone', '(97) 90000-0009'); await p.click('#f-login button'); await p.waitForSelector('#s-senha'); await p.fill('#s-senha', 'boi123'); await p.click('#f-senha button');
  await p.waitForSelector('[data-a=admNegocios]'); await shot('09-painel');
  await p.click('[data-a=admNegocios]'); await shot('10-aprovar-lista'); console.log('pendentes:', await p.locator('.neg-c').count());
  await p.locator('.neg-c', { hasText: 'Valtra' }).click(); await full('11-admin-anuncio');
  await p.click('[data-a=aprovarNegocio]'); await p.waitForTimeout(300); console.log('toast:', await p.textContent('#toast'));
  await p.click('[data-a=voltar]'); await p.locator('.neg-c', { hasText: 'Hilux' }).click(); await p.fill('#ng-mot', 'Falta foto da caminhonete'); await p.click('[data-a=recusarNegocio]'); await p.click('#m-ok'); await p.waitForTimeout(300);
  await p.click('[data-a=voltar]'); await p.click('[data-fneg=aprovado]'); console.log('publicados:', await p.locator('.neg-c').count());
  await p.locator('.neg-c', { hasText: 'Massey' }).click(); await p.click('[data-a=retirarNegocioAdm]'); await p.click('#m-ok'); await p.waitForTimeout(300);
  // João vê aviso
  await p.evaluate(() => window.__rdb.api.sair()); await p.reload(); await p.waitForSelector('#f-login');
  await p.fill('#l-fone', '(97) 98888-1111'); await p.click('#f-login button'); await p.waitForSelector('.home-grid'); await p.click('[data-a=avisos]'); await shot('12-avisos-joao');
  await p.click('[data-a=voltar]'); await p.click('[data-a=negocios]'); await p.click('[data-aneg=venda]'); await shot('13-a-venda'); console.log('à venda (depois):', await p.locator('.neg-c').count());
  await p.locator('.neg-c', { hasText: 'Valtra' }).click(); await p.click('[data-a=retirarNegocio]'); await p.click('#m-ok'); await p.waitForTimeout(300); await shot('14-retirado-por-mim');
  await p.click('[data-a=republicarNegocio]'); await p.waitForTimeout(300); console.log('após republicar:', await p.textContent('.pn-pendente').catch(() => '-'));
  // Maria vê o recusado e o retirado
  await p.evaluate(() => window.__rdb.api.sair()); await p.reload(); await p.waitForSelector('#f-login');
  await p.fill('#l-fone', '(97) 97777-2222'); await p.click('#f-login button'); await p.waitForSelector('.home-grid'); await p.click('[data-a=avisos]'); await shot('15-avisos-maria');
  await p.locator('[data-neg]').first().click(); await full('16-maria-anuncio');
  console.log('erros:', erros);
  await b.close();
})();
