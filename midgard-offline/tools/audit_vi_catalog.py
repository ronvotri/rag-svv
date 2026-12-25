from pathlib import Path
import argparse,json,re,collections
import localize_original as loc

def audit(project):
    catalog=loc.read_po(project/'locale/en.po')
    vi={x['id']:x.get('en','') for x in loc.read_po(project/'locale/vi.po')}
    translations=loc.load_translations(Path(__file__).resolve().parents[1]/'patches/vi-ui.json')
    protected=loc.protected_names(project)
    ids={x['id'] for x in catalog}
    rows=[]
    for x in catalog:
        k=x['id']
        en=x.get('en') or k
        out=vi.get(k,'')
        if out and en!=out:
            continue
        status=('missing' if not out else 'explicit' if translations.get(en)==out else 'protected' if en in protected else 'fallback')
        rows.append(dict(key=k,text=en,status=status))
    files=[q for sub in ['scripts','scenes','addons/svv_offline'] for ext in ['*.gd','*.tscn'] for q in (project/sub).rglob(ext)]
    candidates=[]
    for q in files:
        for n,line in enumerate(q.read_text('utf8',errors='replace').splitlines(),1):
            for m in re.finditer(r'(?:\b(?:text|tooltip_text|placeholder_text|title)\s*=\s*|\btr\(\s*)"([^"\\]+)"',line):
                k=m[1]
                if k in ids or k in vi or not re.search('[a-zA-Z]{3}',k) or re.search('[ạ-ỹđĐ]',k):
                    continue
                candidates.append(dict(file=q.relative_to(project).as_posix(),line=n,text=k))
    return dict(entries=len(catalog),counts=dict(collections.Counter(x['status'] for x in rows)),files=len(files),literal_candidates=len(candidates),rows=rows,literals=candidates)

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('project',type=Path)
    args=parser.parse_args()
    result=audit(args.project)
    output=args.project.parent/'vi-audit.private.json'
    output.write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf8')
    print({k:v for k,v in result.items() if not isinstance(v,list)})

