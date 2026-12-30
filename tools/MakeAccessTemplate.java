import com.healthmarketscience.jackcess.*;import java.io.*;import java.util.*;import java.nio.file.*;
// args: schema.tsv out.accdb [rows.json-ish tsv]   schema line: table \t col:type \t ...   rows line: table \t v \t v ...
public class MakeAccessTemplate{public static void main(String[] a)throws Exception{
 File f=new File(a[1]);f.delete();
 try(Database db=DatabaseBuilder.create(Database.FileFormat.V2010,f)){db.setDateTimeType(DateTimeType.LOCAL_DATE_TIME);
  for(String l:Files.readAllLines(Paths.get(a[0]))){String[] p=l.split("\t");TableBuilder t=new TableBuilder(p[0]);
   for(int i=1;i<p.length;i++){int k=p[i].lastIndexOf(':');String n=p[i].substring(0,k),y=p[i].substring(k+1);
    ColumnBuilder c=new ColumnBuilder(n,y.equals("n")?DataType.DOUBLE:y.equals("i")?DataType.LONG:y.equals("d")?DataType.SHORT_DATE_TIME:y.equals("m")?DataType.MEMO:DataType.TEXT);
    if(y.equals("s"))c.setLengthInUnits(255); if(y.equals("d"))c.putProperty("Format",DataType.TEXT,"yyyy-mm-dd"); t.addColumn(c);}
   t.toTable(db);}
  if(a.length>2)for(String l:Files.readAllLines(Paths.get(a[2]))){String[] p=l.split("\t",-1);Table t=db.getTable(p[0]);Object[] r=new Object[p.length-1];int i=0;
   for(Column c:t.getColumns()){String v=p[++i];r[i-1]=v.equals("\\N")?null:c.getType()==DataType.DOUBLE?(Object)Double.valueOf(v):c.getType()==DataType.LONG?(Object)Integer.valueOf(v):c.getType()==DataType.SHORT_DATE_TIME?(Object)java.time.LocalDate.parse(v).atStartOfDay():v;}
   t.addRow(r);}
 }}}
