"""Shared browser code for uploaded files: list, delete, move to another prompt code.

The server side is nginx WebDAV on /uploads/<category>/<file> (tools/site/nginx-finni-uploads.conf): PUT, DELETE and
MOVE behind the same secret-key cookie as the site. File names are <CODE>__<timestamp>__<name>.<ext>, so moving a
file to another prompt means renaming its code prefix.
"""

# window.FU: helpers used by prompts-all.html (per-prompt lists) and upload.html (gallery actions).
JS_FILES = r"""<script>
window.FU=(()=>{
  const cache={};
  async function list(cat,force){
    if(!force&&cache[cat]) return cache[cat];
    const r=await fetch('uploads/'+cat+'/',{cache:'no-store'});
    cache[cat]=r.ok?(await r.json()).filter(x=>x.type==='file'):[];
    return cache[cat];
  }
  function codeOf(name){const i=name.indexOf('__');return i>0?name.slice(0,i):''}
  async function del(cat,name){
    if(!confirm('Удалить '+name+'?')) return false;
    const r=await fetch('uploads/'+cat+'/'+encodeURIComponent(name),{method:'DELETE'});
    if(!r.ok) throw new Error('удаление: ошибка '+r.status);
    return true;
  }
  // toCat(code) -> category of the target prompt (null: unknown code).
  async function move(cat,name,toCat){
    const to=(prompt('На какой номер перенести? Например G2-17','')||'').trim();
    if(!to) return false;
    const dcat=toCat?toCat(to):cat;
    if(!dcat) throw new Error('нет промпта с номером '+to);
    const rest=codeOf(name)?name.slice(name.indexOf('__')):'__'+name;
    const dest=location.origin+'/uploads/'+dcat+'/'+encodeURIComponent(to+rest);
    const r=await fetch('uploads/'+cat+'/'+encodeURIComponent(name),{method:'MOVE',headers:{Destination:dest}});
    if(!r.ok) throw new Error('перенос: ошибка '+r.status);
    return true;
  }
  return {list,codeOf,del,move,cache};
})();
</script>"""
