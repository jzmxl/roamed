"""Step 1: turn Natural Earth (public domain) into the app's countries and regions. Run: prepare.py <geo folder>"""
import json,sys,re,unicodedata,collections
G=sys.argv[1]
A1=json.load(open(f'{G}/ne_10m_admin_1_states_provinces.geojson'))['features']
A0={f['properties']['ADM0_A3']:f for f in json.load(open(f'{G}/ne_10m_admin_0_countries_gbr.geojson'))['features']}
MOVE={'CYN':'CYP','SOL':'SOM','KAB':'KAZ','ESB':'CYP','WSB':'CYP','USG':'CUB','B35':'GEO','B37':'GEO'}
DROP={'KAS','BRT','PGA','CSI','ATC','CLP','HMD','BRI','SCR','UMI'}
BYREGION={'FRA','ITA','ESP','SVN','LVA','MKD','MLT','PHL','UGA','AZE'}
ENG={}
for k,v in {
'Greater London':'Wandsworth|Merton|Westminster|Kensington and Chelsea|Hounslow|Ealing|Hammersmith and Fulham|Richmond upon Thames|City|Tower Hamlets|Enfield|Barnet|Waltham Forest|Redbridge|Havering|Bexley|Sutton|Hillingdon|Brent|Harrow|Camden|Islington|Lambeth|Southwark|Croydon|Lewisham|Haringey|Kingston upon Thames|Newham|Greenwich|Hackney|Barking and Dagenham|Bromley',
'Cheshire':'Cheshire West and Chester|Cheshire East|Halton|Warrington','Shropshire':'Shropshire|Telford and Wrekin','Gloucestershire':'Gloucestershire|South Gloucestershire',
'Tyne and Wear':'North Tyneside|South Tyneside|Sunderland|Gateshead|Newcastle upon Tyne','County Durham':'Durham|Hartlepool|Stockton-on-Tees|Darlington',
'North Yorkshire':'North Yorkshire|Redcar and Cleveland|Middlesbrough|York','East Riding of Yorkshire':'East Riding of Yorkshire|Kingston upon Hull',
'Lincolnshire':'Lincolnshire|North Lincolnshire|North East Lincolnshire','Essex':'Essex|Southend-on-Sea|Thurrock','Kent':'Kent|Medway','East Sussex':'East Sussex|Brighton and Hove',
'Hampshire':'Hampshire|Portsmouth|Southampton','Dorset':'Dorset|Bournemouth|Poole','Devon':'Devon|Torbay|Plymouth','Cornwall':'Cornwall|Isles of Scilly',
'Somerset':'Somerset|North Somerset|Bath and North East Somerset','Merseyside':'Knowsley|Liverpool|Sefton|Merseyside','Lancashire':'Lancashire|Blackpool|Blackburn with Darwen',
'Cambridgeshire':'Cambridgeshire|Peterborough','Buckinghamshire':'Buckinghamshire|Milton Keynes','Bedfordshire':'Luton|Central Bedfordshire|Bedford','Nottinghamshire':'Nottinghamshire|Nottingham',
'Leicestershire':'Leicestershire|Leicester','Derbyshire':'Derbyshire|Derby','South Yorkshire':'Doncaster|Rotherham|Sheffield|Barnsley','West Yorkshire':'Calderdale|Kirklees|Leeds|Bradford|Wakefield',
'Staffordshire':'Staffordshire|Stoke-on-Trent','Greater Manchester':'Wigan|Stockport|Salford|Bolton|Trafford|Manchester|Oldham|Rochdale|Tameside|Bury',
'Berkshire':'West Berkshire|Wokingham|Bracknell Forest|Royal Borough of Windsor and Maidenhead|Slough|Reading','Wiltshire':'Wiltshire|Swindon',
'West Midlands':'Solihull|Coventry|Birmingham|Sandwell|Dudley|Walsall|Wolverhampton'}.items():
    for x in v.split('|'): ENG[x]=k
FIX={'North Ayshire':'North Ayrshire','Perthshire and Kinross':'Perth and Kinross','Rhondda, Cynon, Taff':'Rhondda Cynon Taf','Eilean Siar':'Outer Hebrides','Shetland Islands':'Shetland','Canary Is.':'Canary Islands',
'Piemonte':'Piedmont','Lombardia':'Lombardy','Toscana':'Tuscany','Sardegna':'Sardinia',"Valle d'Aosta":'Aosta Valley','Trentino-Alto Adige':'Trentino-South Tyrol','Andalucía':'Andalusia','Cataluña':'Catalonia','Islas Baleares':'Balearic Islands',
'País Vasco':'Basque Country','Foral de Navarra':'Navarre','Valenciana':'Valencia','Castilla y León':'Castile and León','Castilla-La Mancha':'Castile-La Mancha','Aragón':'Aragon','Bretagne':'Brittany','Normandie':'Normandy','Corse':'Corsica',
'Guyane française':'French Guiana','Malta Xlokk':'Malta','Malta Majjistral':'Malta'}
NAMES={'ALD':'Åland','FRO':'Faroe Islands','CHN':'China','TWN':'Taiwan','USA':'United States','GBR':'United Kingdom','COD':'DR Congo','COG':'Congo','CIV':'Ivory Coast','CZE':'Czechia','GMB':'Gambia','BHS':'Bahamas','FSM':'Micronesia','IRL':'Ireland','MKD':'North Macedonia','SWZ':'Eswatini',
'PSX':'Palestine','KOS':'Kosovo','SAH':'Western Sahara','IOA':'Christmas and Cocos Islands','VAT':'Vatican City','STP':'São Tomé and Príncipe','CPV':'Cape Verde','TLS':'Timor-Leste','MMR':'Myanmar','PRK':'North Korea','KOR':'South Korea','LAO':'Laos','BRN':'Brunei','RUS':'Russia','SYR':'Syria','MDA':'Moldova','VNM':'Vietnam','IRN':'Iran','TZA':'Tanzania','ATF':'French Southern Lands','SGS':'South Georgia','SHN':'Saint Helena','WLF':'Wallis and Futuna','MAF':'Saint Martin','BLM':'Saint Barthélemy','SPM':'Saint Pierre and Miquelon','VIR':'US Virgin Islands','VGB':'British Virgin Islands','FLK':'Falkland Islands','NLD':'Netherlands','HKG':'Hong Kong','MAC':'Macau','TUR':'Türkiye','SDS':'South Sudan','GNB':'Guinea-Bissau'}
CONT={'SYC':'Africa','MUS':'Africa','SHN':'Africa','ATF':'Africa','MDV':'Asia','IOT':'Asia','SGS':'South America','CYP':'Europe','KOS':'Europe'}
NOTSOV={'TWN','KOS','SAH','ATA'}
SOV={'CHN','ISR','PSX','FRA','KAZ','FIN','DNK','GBR','NLD','CUB','USA','AUS','NZL'}
def slug(s): return re.sub(r'[^a-z0-9]+','-',unicodedata.normalize('NFKD',s).encode('ascii','ignore').decode().lower()).strip('-')
def tidy(n):
    n=re.sub(r'\s*\(.*?\)','',n)
    m=re.sub(r'^(Province of|Region of|Governorate of|State of|Emirate of|Canton of|Department of|Principality of|Autonomous Republic of|Republic of) (the )?','',n)
    m=re.sub(r' (Province|Governorate|Region|Prefecture|County|Department|District|Oblast|Voivodeship|State|Parish|Municipality|Emirate|Autonomous Region|Division)$','',m)
    return m if len(m)>2 else n
feats=[];regs={};seen=set()
LONG=[(' Is.',' Islands'),('Barb.','Barbuda'),('Herz.','Herzegovina'),(' Rep.',' Republic'),('Br. ','British '),(' Ter.',' Territory'),('Fr. ','French '),('N. ','Northern '),('Eq. ','Equatorial '),('St. Vin. and Gren.','Saint Vincent and the Grenadines')]
def full(n):
    for a,b in LONG: n=n.replace(a,b)
    return n
def add(cid,name,geom):
    rid=f'{cid}.{slug(name) or "x"}'
    regs.setdefault(rid,(cid,name));feats.append({'type':'Feature','properties':{'rid':rid,'cid':cid},'geometry':geom});seen.add(cid)
for f in A1:
    p=f['properties'];c=p['adm0_a3'];n0=p['name'] or p['name_en'] or p['admin']
    if c=='RUS' and n0 in('Crimea','Sevastopol'): c='UKR'
    if c=='MAR' and re.search('Dahab|Boujdour',f"{n0} {p['name_en']}"): c='SAH'
    c=MOVE.get(c,c)
    if c in DROP or not f['geometry']: continue
    if c=='GBR': n=ENG.get(n0,n0) if p['geonunit']=='England' else n0
    elif c in BYREGION and p['region']: n=re.sub(r'\s*\(.*?\)| Economic Region','',p['region'])
    else: n=tidy(p['name_en'] or n0)
    if p['adm0_a3']=='CYN': n='Northern Cyprus'
    if c in('IOA',): n=n0
    add(c,FIX.get(n,n),f['geometry'])
for k,f in A0.items():
    if k in DROP or MOVE.get(k,k)!=k: continue
    if k not in seen: add(k,f['properties']['NAME_LONG'],f['geometry'])
json.dump({'type':'FeatureCollection','features':feats},open(f'{G}/regions.geojson','w'))
cs={}
for c in sorted(seen):
    p=A0[c if c in A0 else 'KOS']['properties'] if c in A0 or 'KOS' in A0 else {'TYPE':'','NAME_LONG':'Kosovo','CONTINENT':'Europe','ISO_A2_EH':'XK'}
    iso=p['ISO_A2_EH'];iso={'KOS':'XK','IOA':'CX','PSX':'PS'}.get(c,iso)
    sov=(p['TYPE']=='Sovereign country' or c in SOV) and c not in NOTSOV
    cs[c]={'c':c,'i':iso,'n':full(NAMES.get(c,p['NAME_LONG'])),'k':CONT.get(c,p['CONTINENT']),'s':sov}
print(len(cs),'countries and territories;',sum(x['s'] for x in cs.values()),'sovereign;',len(regs),'regions');print(collections.Counter(x['k'] for x in cs.values() if x['s']))
print('no iso',[x for x in cs.values() if len(x['i'])!=2]);print('names',[x['n'] for x in cs.values()])
P=[f['properties'] for f in json.load(open(f'{G}/ne_10m_populated_places.geojson'))['features']]
city=[]
for p in P:
    c=MOVE.get(p['ADM0_A3'],p['ADM0_A3'])
    if c not in cs: continue
    if p['ADM0_A3']=='RUS' and p['ADM1NAME'] in('Crimea','Sevastopol'): c='UKR'
    cap=p['FEATURECLA'].startswith('Admin-0 capital')
    city.append([p['NAME'],c,round(p['LATITUDE'],3),round(p['LONGITUDE'],3),int(max(p['POP_MAX'],0)),1 if cap else 0])
    if cap and 'cap' not in cs[c]: cs[c]['cap']=re.sub(r',? +D.C.',' DC',p['NAME'])
city.sort(key=lambda x:-x[4]);print(len(city),'cities',city[:3],[x for x in city if x[1]=='GBR'][:60])
print('no capital',[x['n'] for x in cs.values() if x['s'] and 'cap' not in x])
json.dump({'countries':cs,'regions':regs,'cities':city},open(f'{G}/meta.json','w'),ensure_ascii=False)
