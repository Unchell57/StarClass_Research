"""Cache Weather Underground monthly tables; retain source HTML for audit."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import requests
from bs4 import BeautifulSoup
import json

CACHE = Path(__file__).resolve().parents[2] / 'input/raw/weather_sources'
MONTHS = [
 (2001,8,'nl/medemblik','EHKD'), (2002,8,'us/ca/marina-del-rey','KLAX'),
 (2003,9,'es/cadiz','LEJR'), (2004,4,'it/gaeta','LIRL'), (2004,5,'it/gaeta','LIRL'),
 (2005,2,'ar/buenos-aires','SABE'), (2006,10,'us/ca/san-francisco','KSFO'),
 (2007,7,'pt/cascais','LPCS'), (2008,4,'us/fl/miami','KMIA'),
 (2009,8,'se/varberg','ESGG'), (2010,1,'br/rio-de-janeiro','SBRJ'),
 (2011,12,'au/perth','YPPH'), (2012,5,'fr/hyeres','LFTH'),
 (2013,9,'us/ca/san-diego','KSAN'), (2014,6,'it/malcesine','LIPX'),
 (2014,7,'it/malcesine','LIPX'), (2015,11,'ar/buenos-aires','SABE'),
 (2016,4,'us/fl/miami','KMIA'), (2017,7,'dk/troense','EKOD'),
 (2018,10,'us/md/oxford','KESN'), (2019,6,'it/porto-cervo','LIEO')]

def fetch(item):
    year, month, city, station = item
    url = f'https://www.wunderground.com/history/monthly/{city}/{station}/date/{year}-{month}'
    path = CACHE / f'{station}_{year}_{month:02}.html'
    if not path.exists():
        response = requests.get(url, timeout=45)
        response.raise_for_status()
        response.encoding = 'utf-8'
        path.write_text(response.text, encoding='utf-8')
    soup = BeautifulSoup(path.read_text(encoding='utf-8'), 'html.parser')
    rows = []
    for tr in soup.select('table tr'):
        cells = [c.get_text(' ', strip=True) for c in tr.select('th,td')]
        if len(cells) == 17 and '/' in cells[0]:
            rows.append(cells)
    result = {'year':year,'month':month,'station':station,'url':url,
              'title':soup.title.get_text(),'rows':rows}
    path.with_suffix('.json').write_text(json.dumps(result,ensure_ascii=False,indent=2),encoding='utf-8')
    print(year,month,station,len(rows),result['title'],flush=True)

if __name__ == '__main__':
    with ThreadPoolExecutor(max_workers=4) as pool:
        futures = [pool.submit(fetch,item) for item in MONTHS]
        for future in futures:
            try:
                future.result()
            except Exception as error:
                print(type(error).__name__,str(error),flush=True)
