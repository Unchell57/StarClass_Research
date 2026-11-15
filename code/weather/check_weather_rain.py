"""Save adjacent months and daily precipitation evidence. Missing is never zero."""
from concurrent.futures import ThreadPoolExecutor
from datetime import date, timedelta
import json
from pathlib import Path
import requests
from bs4 import BeautifulSoup
from fetch_weather_months import MONTHS, CACHE, fetch

EVENTS = json.loads((Path(__file__).parent/'weather_events.json').read_text())

def daily(event, day):
    year = event['year']
    month, number = map(int,day.split('-'))
    config = next(m for m in MONTHS if m[0]==year and m[1]==month)
    station = event['station']
    url = f'https://www.wunderground.com/history/daily/{config[2]}/{station}/date/{year}-{month}-{number}'
    path = CACHE/f'{station}_{year}_{month:02}_{number:02}.html'
    if not path.exists():
        r=requests.get(url,timeout=40)
        r.raise_for_status()
        r.encoding='utf-8'
        path.write_text(r.text,encoding='utf-8')
    soup=BeautifulSoup(path.read_text(encoding='utf-8'),'html.parser')
    rows=[[c.get_text(' ',strip=True) for c in tr.select('th,td')] for tr in soup.select('table tr')]
    observations=[r for r in rows if len(r)==10 and ('AM' in r[0] or 'PM' in r[0])]
    result={'url':url,'observations':len(observations),'precipitation':sorted(set(r[8] for r in observations)),
            'conditions':sorted(set(r[9] for r in observations))}
    path.with_suffix('.json').write_text(json.dumps(result,indent=2),encoding='utf-8')
    return result

if __name__=='__main__':
    tasks=[]
    with ThreadPoolExecutor(max_workers=4) as pool:
        for year,month,city,station in MONTHS:
            for shifted in [date(year,month,1)-timedelta(days=1),(date(year,month,28)+timedelta(days=4)).replace(day=1)]:
                tasks.append(pool.submit(fetch,(shifted.year,shifted.month,city,station)))
        for event in EVENTS:
            for day in event['dates'].split():
                tasks.append(pool.submit(daily,event,day))
        failures=[]
        for task in tasks:
            try:
                task.result()
            except Exception as error:
                failures.append(str(error))
        print('FAILURES',failures)
