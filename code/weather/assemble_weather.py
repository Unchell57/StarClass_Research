"""Join manually verified racing dates to cached WU daily averages."""
from pathlib import Path
from datetime import datetime
from math import radians, sin, cos, asin, sqrt
import csv
import json
import re
from bs4 import BeautifulSoup

ROOT=Path(__file__).resolve().parents[2]
CACHE=ROOT/'input/raw/weather_sources'
OUT=ROOT/'output/weather_2001_2019'
OUT.mkdir(parents=True,exist_ok=True)
(ROOT/'input/csv').mkdir(parents=True,exist_ok=True)
events=json.loads((Path(__file__).parent/'weather_events.json').read_text())
header=['year','month','day','host_city','host_country','temperature','wind_speed','rain']
rows=[]
audit=[['date','station','temperature_C','wind_kmh','rain','rain_status','observations','daily_url','monthly_url','race_source']]
stations=[['year','host_city','country','station','station_name','station_lat','station_lon','city_lat_approx','city_lon_approx','distance_km_approx','race_dates','calendar_notes','race_source']]
for event in events:
    year=event['year']
    station=event['station']
    star=BeautifulSoup((CACHE/f'star_{year}.html').read_text(encoding='utf-8'),'html.parser')
    canonical=star.find('link',rel='canonical')
    source=canonical['href'] if canonical else (CACHE/f'star_{year}.url').read_text(encoding='utf-8')
    if not source:
        raise ValueError(f'No championship source URL for {year}')
    for md in event['dates'].split():
        month,day=map(int,md.split('-'))
        base=f'{station}_{year}_{month:02}'
        monthly=json.loads((CACHE/f'{base}.json').read_text(encoding='utf-8'))
        matches=[r for r in monthly['rows'] if datetime.strptime(r[0],'%m/%d/%Y').date()==datetime(year,month,day).date()]
        if len(matches)!=1:
            raise ValueError(f'Missing or duplicate weather date {year}-{md}')
        record=matches[0]
        daily=json.loads((CACHE/f'{base}_{day:02}.json').read_text(encoding='utf-8'))
        precipitation=daily['precipitation']
        numeric=[float(re.search(r'[0-9.]+',x).group()) for x in precipitation if re.search(r'[0-9]',x)]
        rain=None
        status='missing_precipitation_observations'
        if numeric and max(numeric)>0:
            rain=1
            status='positive_measured_precipitation'
        elif numeric and len(numeric)==len(precipitation) and any(float(r[16])>0 for r in monthly['rows']):
            rain=0
            status='zero_daily_observations_with_active_monthly_series'
        elif float(record[16])>0:
            rain=1
            status='positive_daily_total_in_monthly_table'
        elif any(float(r[16])>0 for r in monthly['rows']):
            rain=0
            status='zero_daily_total_in_active_monthly_precipitation_series'
        elif numeric and max(numeric)>0:
            rain=1
            status='positive_measured_precipitation'
        elif numeric and len(numeric)==len(precipitation):
            if any(float(r[16])>0 for r in monthly['rows']):
                rain=0
                status='zero_observed_with_active_monthly_precipitation_series'
            else:
                status='all_zero_month_precipitation_unconfirmed'
        elif numeric:
            status='partial_precipitation_coverage'
        row=[year,month,day,event['city'],event['country'],float(record[2]),float(record[11]),rain]
        rows.append(row)
        audit.append([f'{year}-{month:02}-{day:02}',station,row[5],row[6],rain,status,daily['observations'],daily['url'],monthly['url'],source])
    soup=BeautifulSoup((CACHE/f'{base}.html').read_text(encoding='utf-8'),'html.parser')
    text=soup.get_text(' ',strip=True)
    coordinates=re.search(r'Elev .*? ([\d.]+) °([NS]) ([\d.]+) °([EW])',text)
    if not coordinates:
        raise ValueError(f'No coordinates for {station}')
    lat=float(coordinates[1])*(-1 if coordinates[2]=='S' else 1)
    lon=float(coordinates[3])*(-1 if coordinates[4]=='W' else 1)
    dlat=radians(lat-event['lat']); dlon=radians(lon-event['lon'])
    distance=2*6371*asin(sqrt(sin(dlat/2)**2+cos(radians(lat))*cos(radians(event['lat']))*sin(dlon/2)**2))
    name=text[coordinates.end():text.find('Change station',coordinates.end())].strip()
    name=re.sub(r' Station [-\d.]+°$','',name)
    stations.append([year,event['city'],event['country'],station,name,lat,lon,event['lat'],event['lon'],round(distance,1),event['dates'],event['note'],source])
assert len({tuple(r[:3]) for r in rows})==len(rows)
assert rows[0]==[2001,8,5,'Medemblik','NED',16.6,19.4,None]
with (ROOT/'input/csv/weather.csv').open('w',newline='',encoding='utf-8-sig') as stream:
    writer=csv.writer(stream); writer.writerow(header); writer.writerows(rows)
(ROOT/'input/raw/weather_workbook_data.json').write_text(json.dumps({'weather':[header]+rows,'sources':stations,'audit':audit},ensure_ascii=False,indent=2),encoding='utf-8')
print('ROWS',len(rows),'RAIN MISSING',sum(r[-1] is None for r in rows),'RAIN 1',sum(r[-1]==1 for r in rows),'RAIN 0',sum(r[-1]==0 for r in rows))
