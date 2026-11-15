"""Download source pages for the Star championship weather dataset."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import requests
from bs4 import BeautifulSoup

ROOT = Path(__file__).resolve().parents[2]
CACHE = ROOT / 'input' / 'raw' / 'weather_sources'
CACHE.mkdir(parents=True, exist_ok=True)

def download(item):
    year, url = item
    (CACHE / f'star_{year}.url').write_text(url, encoding='utf-8')
    if (CACHE / f'star_{year}.txt').exists():
        return
    response = requests.get(url, timeout=60)
    response.raise_for_status()
    response.encoding = 'utf-8'
    (CACHE / f'star_{year}.html').write_text(response.text, encoding='utf-8')
    soup = BeautifulSoup(response.text, 'html.parser')
    (CACHE / f'star_{year}.txt').write_text(soup.get_text('\n', strip=True), encoding='utf-8')
    print(year, url, flush=True)

if __name__ == '__main__':
    index = requests.get('https://www.starclass.org/history/world-championships', timeout=60)
    index.raise_for_status()
    soup = BeautifulSoup(index.text, 'html.parser')
    links = [(a.get_text()[:4], a['href']) for a in soup.select('a[href]')
             if any(a.get_text().startswith(f'{year} World Championship') for year in range(2001, 2020))]
    with ThreadPoolExecutor(max_workers=4) as pool:
        list(pool.map(download, links))
