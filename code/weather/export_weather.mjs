import fs from 'node:fs/promises';
import {fileURLToPath} from 'node:url';
import {FileBlob, SpreadsheetFile} from '@oai/artifact-tool';

const root = new URL('../../', import.meta.url);
const output = new URL('output/weather_2001_2019/', root);
const data = JSON.parse(await fs.readFile(new URL('input/raw/weather_workbook_data.json', root), 'utf8'));
await fs.mkdir(output, {recursive:true});
const workbook = await SpreadsheetFile.importXlsx(await FileBlob.load(fileURLToPath(new URL('input/raw/weather_template.xlsx', root))));
const weather = workbook.worksheets.getItemAt(0);
weather.getRange(`A1:H${data.weather.length}`).values = data.weather;
const sources = workbook.worksheets.add('Sources');
sources.getRange(`A1:M${data.sources.length}`).values = data.sources;
const audit = workbook.worksheets.add('Daily audit');
audit.getRange(`A1:J${data.audit.length}`).values = data.audit;
for (const [sheet, columns, count] of [[weather,8,data.weather.length],[sources,13,data.sources.length],[audit,10,data.audit.length]]) {
  const range=sheet.getRangeByIndexes(0,0,count,columns);
  range.format.font={name:'Calibri',size:11};
  range.format.rowHeight=23;
  range.format.verticalAlignment='center';
  range.format.columnWidth=16;
  sheet.getRangeByIndexes(0,0,1,columns).format={fill:'#17365D',font:{bold:true,color:'#FFFFFF'},rowHeight:34,wrapText:true};
  sheet.freezePanes.freezeRows(1);
}
weather.getRange('A:C').format.columnWidth=10;
weather.getRange('D:D').format.columnWidth=23;
weather.getRange('F2:G104').setNumberFormat('0.0');
sources.getRange('B:B').format.columnWidth=23;
sources.getRange('E:E').format.columnWidth=52;
sources.getRange('E2:E20').format.wrapText=true;
sources.getRange('J:J').format.columnWidth=22;
sources.getRange('K:K').format.columnWidth=45;
sources.getRange('L:M').format.columnWidth=75;
sources.getRange('L2:M20').format.wrapText=true;
sources.getRange('A2:M20').format.rowHeight=72;
sources.getRange('A23:B29').values=[
 ['Методика','Описание'],
 ['Температура и ветер','Суточные Avg из месячной таблицы Weather Underground, °C и км/ч. Даты сопоставлены явно, лишняя строка предыдущего месяца исключена.'],
 ['Дождь 1','Положительный суточный итог осадков в месячной таблице либо положительные осадки в суточных наблюдениях.'],
 ['Дождь 0','Нулевые суточные наблюдения при работающей серии осадков. Если суточные измерения отсутствуют, используется итог даты в месячной таблице с ненулевыми осадками за месяц. Суточные наблюдения имеют приоритет при расхождении.'],
 ['Пустой rain','Измерения осадков отсутствуют, неполны или полностью нулевая месячная серия не подтверждает сухой день. Проверены соседние месяцы и суточные наблюдения.'],
 ['Расстояние','Приблизительное расстояние по прямой от указанного центра города до координат станции WU. Координаты центра города заданы приближённо и приведены для воспроизводимости.'],
 ['Календарь','Только дни состоявшихся зачётных гонок. Тренировки, отмены и неиспользованные резервные дни исключены. Несколько гонок в день дают одну строку.']
];
sources.getRange('B23:B29').format.columnWidth=55;
sources.getRange('A23:B29').format.wrapText=true;
sources.getRange('A23:B29').format.rowHeight=80;
sources.getRange('A26:B26').format.rowHeight=110;
audit.getRange('F:F').format.columnWidth=58;
audit.getRange('H:J').format.columnWidth=75;
workbook.recalculate();
for (const [sheet,range,file] of [[weather,'A1:H16','weather_preview.png'],[sources,'A1:J7','sources_preview.png'],[audit,'A1:G12','audit_preview.png'],[sources,'A23:B29','method_preview.png']]) {
  const blob=await workbook.render({sheetName:sheet.name,range,scale:1.5,format:'png'});
  await fs.writeFile(new URL(file,output),new Uint8Array(await blob.arrayBuffer()));
}
const result=await SpreadsheetFile.exportXlsx(workbook);
await result.save(fileURLToPath(new URL('weather.xlsx',output)));
// Keep only the delivered workbook after rendering and exporting.
for (const name of ['weather_preview.png','sources_preview.png','audit_preview.png',
                    'method_preview.png','weather.xlsx.inspect.ndjson']) {
  await fs.unlink(new URL(name, output)).catch(error => {
    if (error.code !== 'ENOENT') throw error;
  });
}
console.log('Exported 103 racing days');
