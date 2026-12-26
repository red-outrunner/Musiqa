.pragma library

// Keep queue identities, including duplicates. The input has already been randomized.
function arrange(entries, first, recent, lookup) {
    const output = [], history = [], groups = [new Map(), new Map()];
    function add(item) {
        output.push(item.entry);
        history.unshift(item);
        if (history.length > 3) history.pop();
    }
    for (const entry of entries) {
        const track = lookup(entry.fileUrl) || {};
        const artist = (track.artist || "").trim().toLowerCase();
        const album = (track.album || "").trim().toLowerCase();
        const item = {entry: entry, artist: artist === "unknown artist" ? "" : artist,
                      album: album === "unknown album" ? "" : album};
        if (first && first === entry.id) { add(item); continue; }
        const pool = groups[recent.has(entry.fileUrl) ? 1 : 0];
        const key = item.artist || item.album || entry.fileUrl;
        if (!pool.has(key)) pool.set(key, []);
        pool.get(key).push(item);
    }
    function cost(item) {
        let total = 0;
        for (let i = 0; i < history.length; ++i) {
            const previous = history[i];
            if (previous.entry.fileUrl === item.entry.fileUrl) total += [128, 8, 4][i];
            if (item.artist && item.artist === previous.artist) total += [32, 4, 1][i];
            if (item.album && item.album === previous.album) total += [16, 2, 1][i];
        }
        return total;
    }
    // A max heap keeps prolific artists spread across a long queue. Look at
    // a bounded number of alternatives so a large library stays responsive.
    const heap = [];
    function push(group) {
        let i = heap.length;
        while (i > 0) {
            const parent = (i - 1) >> 1;
            if (heap[parent].length >= group.length) break;
            heap[i] = heap[parent];
            i = parent;
        }
        heap[i] = group;
    }
    function pop() {
        const top = heap[0], last = heap.pop();
        if (heap.length) {
            let i = 0;
            while (2 * i + 1 < heap.length) {
                let child = 2 * i + 1;
                if (child + 1 < heap.length && heap[child + 1].length > heap[child].length) ++child;
                if (last.length >= heap[child].length) break;
                heap[i] = heap[child];
                i = child;
            }
            heap[i] = last;
        }
        return top;
    }
    for (const pool of groups) {
        let remaining = 0;
        pool.forEach(group => { push(group); remaining += group.length; });
        while (heap.length) {
            const choices = [];
            let best, index, score = Infinity;
            while (heap.length && choices.length < 8 && score > 0) {
                const group = pop();
                choices.push(group);
                for (let i = group.length - 1; i >= Math.max(0, group.length - 12); --i) {
                    const penalty = cost(group[i]);
                    if (penalty < score) { best = group; index = i; score = penalty; }
                    if (!score) break;
                }
                if (group.length * 2 >= remaining && score < 16) break;
            }
            add(best[index]);
            best[index] = best[best.length - 1];
            best.pop();
            --remaining;
            for (const choice of choices) if (choice.length) push(choice);
        }
    }
    return output;
}
