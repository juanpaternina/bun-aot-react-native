import React, { useEffect, useState } from 'react';
import { FlatList, Platform, StyleSheet, Text, View } from 'react-native';

const t0 = Date.now();

function work(n: number) {
  const items = [];
  for (let i = 0; i < n; i++) items.push({ id: i, price: i % 97, title: 'item ' + i });
  return items.filter(x => x.price > 10).sort((a, b) => a.price - b.price || a.id - b.id);
}

export default function App() {
  const [ticks, setTicks] = useState(0);
  const [promise, setPromise] = useState('pending');
  const [ms, setMs] = useState(0);
  const [rows, setRows] = useState<{ id: number; title: string }[]>([]);
  const engine = (globalThis as any).HermesInternal ? 'Hermes' : 'Bun AoT';

  useEffect(() => {
    console.log('BENCH mounted engine=' + engine + ' ms=' + (Date.now() - t0));
    (async () => {
      await new Promise<void>(r => setTimeout(r, 10));
      setPromise('resolved');
      console.log('BENCH promise+timer ok');
    })();
    const a = Date.now();
    let out: any[] = [];
    for (let i = 0; i < 20; i++) out = work(4000);
    setMs(Date.now() - a);
    console.log('BENCH js_work ms=' + (Date.now() - a) + ' rows=' + out.length);
    setRows(out.slice(0, 40));
    const id = setInterval(() => setTicks(x => x + 1), 250);
    return () => clearInterval(id);
  }, [engine]);

  useEffect(() => {
    if (ticks === 8) console.log('BENCH 8 interval renders ok');
  }, [ticks]);

  return (
    <View style={styles.screen}>
      <Text style={styles.title}>React Native on {engine}</Text>
      <Text style={styles.line}>{Platform.OS} {Platform.Version}</Text>
      <Text style={styles.line}>counter: {ticks}</Text>
      <Text style={styles.line}>promise: {promise}</Text>
      <Text style={styles.line}>JS work: {ms} ms</Text>
      <FlatList data={rows} keyExtractor={x => String(x.id)} renderItem={({ item }) => <Text style={styles.row}>{item.title}</Text>} />
    </View>
  );
}

const styles = StyleSheet.create({
  screen: { flex: 1, paddingTop: 80, paddingHorizontal: 24, backgroundColor: '#fff' },
  title: { fontSize: 24, fontWeight: '700', color: '#111', marginBottom: 12 },
  line: { fontSize: 18, color: '#222', marginBottom: 4 },
  row: { fontSize: 15, color: '#555', paddingVertical: 4 },
});
