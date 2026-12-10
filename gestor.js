'use strict';
const $ = (id) => document.getElementById(id);
function el(tag, text, cls) {
  const n = document.createElement(tag);
  if (text !== undefined) n.textContent = text;
  if (cls) n.className = cls;
  return n;
}
const campos = {
  proyecto:['Título','Estudiante','Lista','URL del sistema','URL del repositorio','Objetivo','Alcance'],
  tareas:['ID','Tarea','Hito','Rol','Responsable','Inicio','Término','Depende de','Estado'],
  problema:['ID','Aspecto','Descripción','Impacto en el diseño'],
  requisitos:['ID','Requerimiento','Tipo','Criterio de aceptación','Control'],
  nube:['ID','Proveedor','Servicio equivalente','Seguridad','Disponibilidad','Configuración comparable','Costo mensual USD','Fuente de cálculo','Beneficios','Limitaciones','Riesgos','Decisión y RF/RNF'],
  controles:['ID','Control','Riesgo mitigado','Punto de aplicación','Capa','Requerimiento','Impacto','Estado'],
  implementacion:['ID','Configuración','Fecha','Responsable','Comando o archivo','Justificación','Tarea o control','Evidencia'],
  pruebas:['ID','Prueba','Objetivo','Comando o acción','Esperado','Obtenido','Estado','Control','Evidencia'],
  hallazgos:['ID','Hallazgo','Clasificación','RF/RNF','Control','Impacto','Corrección o mejora'],
  cia:['ID','Dimensión','Control','Verificación','Impacto operativo'],
  riesgos:['ID','Riesgo residual','Impacto en continuidad','Acción de mejora','Control','Gobierno TI','Estado'],
  gobierno:['ID','Ámbito','Responsable','Criterio','Evidencia o verificación'],
  evidencias:['ID','Título','Descripción','Tarea o control','Fecha','Imagen']
};
const nombres={resumen:'Resumen',proyecto:'Ficha del proyecto',tareas:'Planificación',problema:'Problemática',requisitos:'Requerimientos',nube:'Comparación cloud',controles:'Controles NIST',implementacion:'Bitácora',pruebas:'Pruebas',hallazgos:'Hallazgos',cia:'Análisis CIA',riesgos:'Riesgos residuales',gobierno:'Gobierno TI',evidencias:'Evidencias'};
const opciones={tareas:{Rol:['Administración','Desarrollo','Auditoría'],Estado:['Pendiente','En curso','Completada']},controles:{Estado:['Diseñado','Implementado','Verificado']},pruebas:{Estado:['Pendiente','Aprobada','Fallida']},riesgos:{Estado:['Abierto','En tratamiento','Cerrado']},hallazgos:{Clasificación:['Falla','Desviación','Comportamiento esperado','Riesgo']}};
const capitulos=[['1. Planificación y gestión',['tareas']],['2. Problemática y requerimientos',['problema','requisitos']],['3. Alternativas cloud y decisión',['nube']],['4. Controles y capas de protección',['controles']],['5. Implementación y evidencias',['implementacion','evidencias']],['6. Validación y hallazgos',['pruebas','hallazgos']],['7. Evaluación final',['cia','riesgos','gobierno']]];
let datos,db,activa='resumen',edicion;
function validar(obj){
  if(!obj || obj.version!==1) throw Error('Versión de proyecto desconocida.');
  for(const [k,keys] of Object.entries(campos)){
    if(!Array.isArray(obj[k]) || (k==='proyecto' && obj[k].length!==1)) throw Error('Falta la sección '+nombres[k]);
    const ids=new Set();
    for(const row of obj[k]){
      if(!row || keys.some(key=>typeof row[key]!=='string')) throw Error('Campos incompletos en '+nombres[k]);
      if(k!=='proyecto' && (!row.ID.trim() || ids.has(row.ID))) throw Error('ID vacío o duplicado en '+nombres[k]);
      ids.add(row.ID);
      if(k==='evidencias' && row.Imagen && !/^data:image\/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$/.test(row.Imagen)) throw Error('Formato de imagen no permitido.');
    }
  }
  return obj;
}
function almacenamiento(){return new Promise((resolve,reject)=>{const q=indexedDB.open('TI3062-gestor',1);q.onupgradeneeded=()=>q.result.createObjectStore('proyectos');q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)})}
function leer(){return new Promise((resolve,reject)=>{const q=db.transaction('proyectos').objectStore('proyectos').get('13');q.onsuccess=()=>resolve(q.result);q.onerror=()=>reject(q.error)})}
function guardar(obj){return new Promise((resolve,reject)=>{const tx=db.transaction('proyectos','readwrite');tx.objectStore('proyectos').put(obj,'13');tx.oncomplete=resolve;tx.onabort=()=>reject(tx.error||Error('Almacenamiento insuficiente.'));tx.onerror=()=>reject(tx.error)})}
function avisar(s){$('estado').textContent=s}
function btn(text,cb,cls){const b=el('button',text,cls);b.type='button';b.onclick=cb;return b}
function ficha(key,row){
  const d=el('dl',undefined,'ficha');
  for(const k of campos[key]){
    if(k==='Imagen')continue;
    d.append(el('dt',k),el('dd',row[k]||'Pendiente de registro'));
  }
  const f=document.createDocumentFragment();f.append(d);
  if(key==='evidencias' && row.Imagen){const img=el('img',undefined,'prueba');img.alt=row.Título;img.src=row.Imagen;f.append(img)}
  return f;
}
function indicadores(){
  const n=datos.tareas.length, done=datos.tareas.filter(x=>x.Estado==='Completada').length;
  return {'Avance por tareas':(n?Math.round(100*done/n):0)+'%','Tareas completadas':done+' / '+n,'Controles implementados':datos.controles.filter(x=>['Implementado','Verificado'].includes(x.Estado)).length,'Pruebas aprobadas':datos.pruebas.filter(x=>x.Estado==='Aprobada').length,'Pruebas fallidas':datos.pruebas.filter(x=>x.Estado==='Fallida').length,'Riesgos abiertos':datos.riesgos.filter(x=>x.Estado!=='Cerrado').length};
}
function tabla(div,heads,rows){
  const t=el('table',undefined,'tabla'),h=el('thead'),r=el('tr');for(const col of heads) r.append(el('th',col));h.append(r);t.append(h);
  const b=el('tbody');for(const row of rows){const tr=el('tr');for(const v of row)tr.append(el('td',v));b.append(tr)}t.append(b);div.append(t);
}
function resumen(div){
  const p=datos.proyecto[0]; div.append(el('h1',p.Título),el('p',p.Objetivo));
  const m=el('div',undefined,'metricas');for(const [k,v] of Object.entries(indicadores())){const c=el('div',undefined,'metrica');c.append(el('b',v),el('span',k));m.append(c)}div.append(m);
  const panel=el('section',undefined,'panel');panel.append(el('h2','Tareas por estado'));tabla(panel,['Estado','Cantidad'],opciones.tareas.Estado.map(e=>[e,datos.tareas.filter(x=>x.Estado===e).length]));div.append(panel);
  const pendientes=datos.tareas.filter(x=>x.Estado!=='Completada');if(pendientes.length){div.append(el('h2','Próximas tareas'));tabla(div,['Tarea','Responsable','Término'],pendientes.slice(0,5).map(t=>[t.Tarea,t.Rol,t.Término]))}
}
function render(){
  $('nav').replaceChildren();for(const [k,n] of Object.entries(nombres)){const b=btn(n,()=>{activa=k;render()});if(activa===k)b.setAttribute('aria-current','page');$('nav').append(b)}
  const div=$('contenido');div.replaceChildren();if(activa==='resumen'){resumen(div);return}
  const bar=el('div',undefined,'bar');bar.append(el('h1',nombres[activa]));if(activa!=='proyecto')bar.append(btn('Añadir registro',()=>editar(activa,-1),'primario'));div.append(bar);
  datos[activa].forEach((row,i)=>{const c=el('details');if(activa==='proyecto')c.open=true;c.append(el('summary',activa==='proyecto'?row.Título:row.ID+' · '+row[campos[activa][1]],'entrada'),ficha(activa,row),btn('Editar',()=>editar(activa,i),'mini'));div.append(c)});
  if(!datos[activa].length)div.append(el('p','Sin registros todavía.','nota'));
}
function editar(key,i){
  edicion={key,i};const row=datos[key][i]||{};$('formTitulo').textContent=(i<0?'Añadir · ':'Editar · ')+nombres[key];$('campos').replaceChildren();
  for(const k of campos[key]){const label=el('label',k);const id='f'+campos[key].indexOf(k);label.htmlFor=id;let f;
    if(k==='Imagen'){f=el('input');f.type='file';f.accept='image/png,image/jpeg,image/webp';}
    else if(opciones[key]?.[k]){f=el('select');for(const s of opciones[key][k])f.append(el('option',s));f.value=row[k]||opciones[key][k][0]}
    else{f=el(['Inicio','Término','Fecha','ID','Lista'].includes(k)?'input':'textarea');if(['Inicio','Término','Fecha'].includes(k))f.type='date';f.value=row[k]||'';if(k==='ID'||(key==='proyecto'&&k==='Título')) f.required=true;if(k==='ID' && i>=0)f.readOnly=true;}
    f.id=id;f.name=k;$('campos').append(label,f);
  }$('editor').showModal();
}
function leerImagen(f){return new Promise((ok,fail)=>{const r=new FileReader();r.onload=()=>ok(r.result);r.onerror=()=>fail(r.error);r.readAsDataURL(f)})}
$('form').onsubmit=async(e)=>{e.preventDefault();try{const {key,i}=edicion,next=structuredClone(datos),row={};for(const k of campos[key]){const f=$('form').elements.namedItem(k);if(k==='Imagen'){const file=f.files[0];if(file && file.size>6*1024*1024)throw Error('Usa una imagen de hasta 6 MB.');row[k]=file?await leerImagen(file):(datos[key][i]?.Imagen||'')}else row[k]=f.value.trim()}
  if(key==='tareas' && row.Inicio && row.Término && row.Inicio>row.Término)throw Error('La fecha de término debe ser posterior o igual al inicio.');
  if(i<0)next[key].push(row);else next[key][i]=row;validar(next);await guardar(next);datos=next;$('editor').close();render();avisar('Cambio guardado en este navegador.')}catch(err){alert(err.message)}};
$('cancelar').onclick=()=>$('editor').close();
$('exportar').onclick=()=>{const u=URL.createObjectURL(new Blob([JSON.stringify(datos,null,2)],{type:'application/json'}));const a=el('a');a.href=u;a.download='proyecto-'+datos.proyecto[0].Lista+'.json';a.click();setTimeout(()=>URL.revokeObjectURL(u),1500)};
$('importar').onclick=()=>$('archivo').click();
$('archivo').onchange=async(e)=>{try{const f=e.target.files[0];if(!f)return;const next=validar(JSON.parse(await f.text()));if(!confirm('¿Reemplazar la copia de este navegador por el proyecto importado?'))return;await guardar(next);datos=next;render();avisar('Proyecto completo restaurado.')}catch(err){avisar('Importación cancelada. '+err.message)}finally{e.target.value=''}};
function informe(){
  const out=$('informe');out.replaceChildren();const p=datos.proyecto[0];out.append(el('p','INACAP · TI3062 · Evaluación 4'),el('h1',p.Título),ficha('proyecto',p),el('p','Generado el '+new Date().toLocaleString('es-CL',{timeZone:'America/Santiago'})+' · Hora de Chile'));
  for(const [nombre,keys] of capitulos){const sec=el('section');sec.append(el('h2',nombre));
    if(keys.includes('tareas')){tabla(sec,['Indicador','Valor'],Object.entries(indicadores()));tabla(sec,['Hito / tarea','Rol','Inicio','Término','Estado'],datos.tareas.map(t=>[t.Hito+' / '+t.Tarea,t.Rol,t.Inicio,t.Término,t.Estado]))}
    if(keys.includes('nube'))tabla(sec,['Proveedor','Servicio','Costo mensual USD','Disponibilidad'],datos.nube.map(r=>[r.Proveedor,r['Servicio equivalente'],r['Costo mensual USD'],r.Disponibilidad]));
    for(const k of keys){sec.append(el('h3',nombres[k]));if(!datos[k].length)sec.append(el('p','Sin registros.'));for(const row of datos[k]){const block=el('div',undefined,'bloque');block.append(el('h4',row.ID+' · '+row[campos[k][1]]),ficha(k,row));sec.append(block)}}out.append(sec)}
}
$('pdf').onclick=async()=>{informe();await Promise.all(Array.from($('informe').images,img=>img.decode().catch(()=>{})));window.print()};window.addEventListener('beforeprint',()=>{if(datos)informe()});
(async()=>{try{db=await almacenamiento();const original=await leer();if(original){datos=validar(original)}else{const r=await fetch('data/proyecto-13.json',{cache:'no-store'});if(!r.ok)throw Error('No se pudo abrir el JSON del proyecto.');datos=validar(await r.json());await guardar(datos)}render()}catch(err){avisar('No se pudo abrir el proyecto. '+err.message)}})();

