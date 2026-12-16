+++
title = "Exploring CPU Caches"
author = ["David Álvarez Rosa"]
date = 2026-12-16T19:17:00+00:00
tags = ["blog", "performance"]
draft = false
subtitle = "Memory hierarchy."
image = "images/exploring-cpu-caches.png"
+++

A few decades ago, performance was bottlenecked by CPU compute.
Nowadays, even commodity hardware is ticking at extremely fast
frequencies, 4 GHz+, with periods of 250 ps.[^fn:1]  Latencies are now mostly dominated by data
access, with a main memory access of 100 ns (400x a cycle).  Modern CPUs
include three levels of caching for data access, which can drop latency
below 1 ns.

<figure class="latency">
  <figcaption><p><strong>Orders of magnitude.</strong>  Latency to fetch
  data, log scale.  Scaled so an L1 hit takes one second, DRAM takes 2.3 minutes, an SSD read 8 hours, an HDD 147 days, and a
  packet to Sydney 12 years.</p></figcaption>
  <div class="chart">
    <div class="plot" role="img" aria-label="Log-scale bar chart of access times. l1d 0.79 ns, l2 2.61 ns, l3 9.79 ns, dram 107 ns, ssd 23 micros, lan 0.48 ms, hdd 10 ms, sydney 287 ms.  Scaled so l1d takes 1 s: l2 3.3 s, l3 12 s, dram 2.3 min, ssd 8.1 h, lan 7.0 days, hdd 147 days, sydney 12 years.">
      <div class="row"><span class="name">l1d</span><span class="track"><span class="bar" style="width:8.2%"></span></span><span class="val">0.79 ns</span><span class="scaled">1 s</span></div>
      <div class="row"><span class="name">l2</span><span class="track"><span class="bar" style="width:12.9%"></span></span><span class="val">2.61 ns</span><span class="scaled">3.3 s</span></div>
      <div class="row"><span class="name">l3</span><span class="track"><span class="bar" style="width:18.1%"></span></span><span class="val">9.79 ns</span><span class="scaled">12 s</span></div>
      <div class="row"><span class="name">dram</span><span class="track"><span class="bar" style="width:27.5%"></span></span><span class="val">107 ns</span><span class="scaled">2.3 min</span></div>
      <div class="row"><span class="name">ssd</span><span class="track"><span class="bar" style="width:48.7%"></span></span><span class="val">23 &#181;s</span><span class="scaled">8.1 h</span></div>
      <div class="row"><span class="name">lan</span><span class="track"><span class="bar" style="width:60.7%"></span></span><span class="val">0.48 ms</span><span class="scaled">7.0 days</span></div>
      <div class="row"><span class="name">hdd</span><span class="track"><span class="bar" style="width:72.7%"></span></span><span class="val">10 ms</span><span class="scaled">147 days</span></div>
      <div class="row"><span class="name">sydney</span><span class="track"><span class="bar" style="width:86.0%"></span></span><span class="val">287 ms</span><span class="scaled">12 years</span></div>
      <div class="row"><span class="name"></span><span class="axis"><span style="left:9.09%">1 ns</span><span class="alt" style="left:36.36%">1 &#181;s</span><span style="left:63.64%">1 ms</span><span class="alt" style="left:90.91%">1 s</span></span><span class="val"></span></div>
    </div>
  </div>
</figure>
<style>
  figure.latency { color: var(--text); margin: 0 0 1.4rem; }
  figure.latency .chart {
    border: 2px solid var(--text); padding: 1.1rem 0.8rem; box-sizing: border-box;
  }
  figure.latency .plot {
    max-width: 38rem; margin: 0 auto; font-size: var(--fs-body);
    display: grid; grid-template-columns: max-content 1fr max-content max-content; align-items: stretch;
  }
  figure.latency .row { display: contents; }
  figure.latency .name {
    font-family: var(--font-sc); white-space: nowrap;
    display: flex; align-items: center; justify-content: flex-end;
    padding-right: 0.8rem;
  }
  figure.latency .track {
    display: flex; align-items: center;
    border-left: 2px solid var(--text); padding: 0.35rem 0;
  }
  figure.latency .bar {
    flex: none; height: 1.2rem; box-sizing: border-box;
    border: 1.5px solid var(--text); background-color: var(--bg);
    background-image: repeating-linear-gradient(-45deg, var(--text) 0, var(--text) 0.5px, transparent 1.2px, transparent 6.3px, var(--text) 7px);
  }
  figure.latency .val {
    font-family: var(--font-body); white-space: nowrap;
    display: flex; align-items: center; padding-left: 0.6rem;
  }
  figure.latency .scaled {
    font-family: var(--font-body); white-space: nowrap;
    display: flex; align-items: center; justify-content: flex-end;
    padding-left: 1rem;
  }
  figure.latency .axis {
    position: relative; height: 1.9rem;
    border-top: 2px solid var(--text); border-left: 2px solid var(--text);
  }
  figure.latency .axis span {
    position: absolute; top: 0.45rem; transform: translateX(-50%);
    font-family: var(--font-body); white-space: nowrap;
  }
  figure.latency .axis span::before {
    content: ""; position: absolute; left: 50%; top: -0.45rem; height: 0.4rem;
    border-left: 2px solid var(--text); transform: translateX(-1px);
  }
  @media (min-width: 861px) {
    figure.latency figcaption { padding-top: 0; margin-top: -0.3rem; }
  }
  @media (max-width: 520px) {
    figure.latency .plot { grid-template-columns: max-content 1fr max-content; }
    figure.latency .scaled { display: none; }
    figure.latency .axis .alt { color: transparent; }
  }
</style>

The box is an AMD Ryzen 7 PRO 8700GE (Zen 4) [tuned for benchmarking](/posts/tuning-a-server-for-benchmarking/).
Each core has 32 KiB of L1 data cache (L1d), 1 MiB of L2, and the eight
cores share 16 MiB of L3.


## Cache lines {#cache-lines}

The CPU loads data in 64-byte chunks, called cache lines (e.g. a line
holds sixteen 32-bit integers).  We can visualize the effect of cache
lines with the following benchmark that triples every K-th element of an
array.[^fn:2]

```cpp
auto BM_Step(benchmark::State& state) -> void {
  const auto K = state.range(0);
  auto array = std::vector<std::uint32_t>(64 * 1024 * 1024);
  for (auto _ : state) {
    for (auto i = std::size_t{0}; i < array.size(); i += K) {
      array[i] *= 3;
    }
    benchmark::ClobberMemory();
  }
}
```

Intuitively, we expect that as K increases, time drops proportionally.
For example, K=2 is doing half the multiplications of K=1, which would
imply half the runtime.  However, with cores ticking at 4 GHz, the CPU
latency is negligible compared to data access latencies.  Since each
64-byte cache line holds 16 integers, any value up to K=16 is fetching
exactly the same number of lines, which leads to a flat line.

<figure class="kth">
  <figcaption><p><strong>Every K-th int.</strong>  Time to multiply every
  K-th element of an array.  Up to
  K=16 every 64-byte line is still touched, and the time
  stays at 38 ms.  Past it, each doubling skips half the lines.</p></figcaption>
  <div class="chart">
    <div class="plot" role="img" aria-label="Line chart of time
         per pass against the step K, from 1 to 1024.  K 1: 39.0 ms, K 2: 38.5 ms, K 4: 38.2 ms, K 8: 37.6 ms, K 16: 38.4 ms, K 32: 25.2 ms, K 64: 10.4 ms, K 128: 9.17 ms, K 256: 10.3 ms, K 512: 5.24 ms, K 1024: 2.79 ms.">
      <span class="name title">ms</span><span class="top"></span>
      <span></span>
      <div class="area">
        <span class="ytick" style="top:100%">0</span>
        <span class="ytick" style="top:79.34%">10</span>
        <span class="ytick" style="top:58.68%">20</span>
        <span class="ytick" style="top:38.02%">30</span>
        <span class="ytick" style="top:17.36%">40</span>
        <div class="inner">
          <span class="hatch" style="clip-path:polygon(0% 100%, 0% 19.42%, 10% 20.45%, 20% 21.07%, 30% 22.31%, 40% 20.66%, 50% 47.93%, 60% 78.51%, 70% 81.05%, 80% 78.72%, 90% 89.17%, 100% 94.24%, 100% 100%)"></span>
          <svg viewBox="0 0 100 100" preserveAspectRatio="none"><polyline class="line" points="0,19.42 10,20.45 20,21.07 30,22.31 40,20.66 50,47.93 60,78.51 70,81.05 80,78.72 90,89.17 100,94.24"/></svg>
          <span class="lab" style="left:40%;top:20.66%"><span class="name">one line</span><strong>38.4</strong></span>
          <span class="lab right" style="left:50%;top:47.93%">25.2</span>
          <span class="lab" style="left:100%;top:94.24%">2.79</span>
          <svg viewBox="0 0 100 100" preserveAspectRatio="none">
            <g><title>K = 1: 39.0 ms</title><path class="dot" d="M0,19.42 h0"/><path class="dot in" d="M0,19.42 h0"/></g>
            <g><title>K = 2: 38.5 ms</title><path class="dot" d="M10,20.45 h0"/><path class="dot in" d="M10,20.45 h0"/></g>
            <g><title>K = 4: 38.2 ms</title><path class="dot" d="M20,21.07 h0"/><path class="dot in" d="M20,21.07 h0"/></g>
            <g><title>K = 8: 37.6 ms</title><path class="dot" d="M30,22.31 h0"/><path class="dot in" d="M30,22.31 h0"/></g>
            <path class="dot key" d="M40,20.66 h0"><title>K = 16: 38.4 ms</title></path>
            <g><title>K = 32: 25.2 ms</title><path class="dot" d="M50,47.93 h0"/><path class="dot in" d="M50,47.93 h0"/></g>
            <g><title>K = 64: 10.4 ms</title><path class="dot" d="M60,78.51 h0"/><path class="dot in" d="M60,78.51 h0"/></g>
            <g><title>K = 128: 9.17 ms</title><path class="dot" d="M70,81.05 h0"/><path class="dot in" d="M70,81.05 h0"/></g>
            <g><title>K = 256: 10.3 ms</title><path class="dot" d="M80,78.72 h0"/><path class="dot in" d="M80,78.72 h0"/></g>
            <g><title>K = 512: 5.24 ms</title><path class="dot" d="M90,89.17 h0"/><path class="dot in" d="M90,89.17 h0"/></g>
            <g><title>K = 1024: 2.79 ms</title><path class="dot" d="M100,94.24 h0"/><path class="dot in" d="M100,94.24 h0"/></g>
          </svg>
        </div>
      </div>
      <span class="name title xtitle">k</span>
      <div class="xaxis"><span class="few" style="left:0%">1</span><span class="alt" style="left:10%">2</span><span style="left:20%">4</span><span class="alt" style="left:30%">8</span><span style="left:40%">16</span><span class="alt few" style="left:50%">32</span><span style="left:60%">64</span><span class="alt" style="left:70%">128</span><span style="left:80%">256</span><span class="alt" style="left:90%">512</span><span class="few" style="left:100%">1024</span></div>
    </div>
  </div>
</figure>
<style>
  figure.kth { color: var(--text); margin: 0 0 1.4rem; }
  figure.kth .chart {
    border: 2px solid var(--text); padding: 1.1rem 0.8rem; box-sizing: border-box;
    container-type: inline-size;
  }
  figure.kth .plot {
    max-width: 38rem; margin: 0 auto; font-size: var(--fs-body); line-height: 1.2;
    display: grid; grid-template-columns: 3.4rem 1fr;
    -webkit-print-color-adjust: exact; print-color-adjust: exact;
  }
  figure.kth .name { font-family: var(--font-sc); white-space: nowrap; }
  figure.kth .title { text-align: right; padding-right: 0.75rem; }
  figure.kth .xtitle { padding-top: 0.5rem; }
  figure.kth .top { position: relative; height: 1.7rem; margin: 0 1.5rem 0 calc(1.7rem + 2px); }
  figure.kth .area {
    position: relative; height: 12.7rem;
    border-left: 2px solid var(--text); border-bottom: 2px solid var(--text);
  }
  figure.kth .ytick {
    position: absolute; right: 100%; margin-right: 2px; padding-right: 0.75rem;
    transform: translateY(-50%); white-space: nowrap;
  }
  figure.kth .ytick::after {
    content: ""; position: absolute; right: 0; top: 50%; width: 0.4rem;
    border-top: 2px solid var(--text); margin-top: -1px;
  }
  figure.kth .inner { position: absolute; top: 0; bottom: 0; left: 1.7rem; right: 1.5rem; }
  figure.kth .hatch {
    position: absolute; top: 0; left: 0; width: 100%; height: 100%;
    background-image: repeating-linear-gradient(-45deg, var(--text) 0, var(--text) 0.5px, transparent 1.2px, transparent 6.3px, var(--text) 7px);
  }
  figure.kth svg { position: absolute; top: 0; left: 0; width: 100%; height: 100%; overflow: visible; }
  figure.kth .line { fill: none; stroke: var(--text); stroke-width: 2.5; stroke-linejoin: round; vector-effect: non-scaling-stroke; }
  figure.kth .dot { fill: none; stroke: var(--text); stroke-width: 8; stroke-linecap: round; vector-effect: non-scaling-stroke; }
  figure.kth .dot.in { stroke: var(--bg); stroke-width: 5; }
  figure.kth .dot.key { stroke-width: 10; }
  figure.kth .lab {
    position: absolute; transform: translate(-50%, -100%); margin-top: -0.5rem;
    background: var(--bg); padding: 0 0.15em; line-height: 1.1;
    white-space: nowrap; text-align: center;
  }
  figure.kth .lab span { display: block; }
  figure.kth .xaxis { position: relative; height: 2rem; margin: 0 1.5rem 0 calc(1.7rem + 2px); }
  figure.kth .xaxis span { position: absolute; top: 0.5rem; transform: translateX(-50%); white-space: nowrap; }
  figure.kth .lab strong { display: block; font-weight: 700; }
  figure.kth .lab.right { transform: translate(0, -100%); margin: 0.15rem 0 0 0.6rem; }
  @media (min-width: 861px) {
    figure.kth figcaption { padding-top: 0; margin-top: -0.3rem; }
  }
  @container (max-width: 36.5rem) {
    figure.kth .xaxis .alt { display: none; }
  }
  @container (max-width: 24rem) {
    figure.kth .xaxis span { display: none; }
    figure.kth .xaxis .few { display: inline; }
  }
</style>

Past K=16 the loop skips cache lines, and the time falls, 25.2 ms at
K=32, 2.79 ms at K=1024.  Squeezing those last nanos is more about
optimizing data access rather than optimizing the computation.


## Cache levels {#cache-levels}

We can visualize cache levels with another benchmark that traverses a
linked list.  While the list fits in a level, every load hits there.
Once it is larger, loads spill to the next level.

```cpp
auto BM_Size(benchmark::State& state) -> void {
  auto list = std::list<std::uint32_t>(state.range(0) * 1024 / 32);
  std::ranges::generate(list, std::mt19937{42});
  list.sort();
  for (auto _ : state) {
    for (auto& value : list) {
      benchmark::DoNotOptimize(value);
    }
  }
}
```

Walked in address order, the prefetcher would fetch ahead and hide the
cache levels, so we `sort` the nodes to make the next address
unpredictable.

<figure class="sizes">
  <figcaption><p><strong>Time per node.</strong>  A <code>std::list</code>
  from 4 KiB to 512 MiB, log scale.  Each plateau is a level that holds
  the whole list, and each cliff is a cache size, 32 KiB, 1 MiB and
  16 MiB.</p></figcaption>
  <div class="chart">
    <div class="plot" role="img" aria-label="Line chart of time per node against list size, log scale.  4 KiB 0.54 ns, 8 KiB 0.67 ns, 16 KiB 0.79 ns, 32 KiB 0.95 ns, 64 KiB 2.13 ns, 128 KiB 2.46 ns, 256 KiB 2.61 ns, 512 KiB 3.37 ns, 1 MiB 4.23 ns, 2 MiB 8.41 ns, 4 MiB 9.79 ns, 8 MiB 12.7 ns, 16 MiB 32.6 ns, 32 MiB 75.7 ns, 64 MiB 88.7 ns, 128 MiB 98.4 ns, 256 MiB 103 ns, 512 MiB 107 ns.">
      <span class="name title">ns</span>
      <div class="top name"><span style="left:8.82%">l1d</span><span style="left:32.35%">l2</span><span style="left:58.82%">l3</span><span style="left:85.29%">dram</span></div>
      <span></span>
      <div class="area">
        <span class="ytick" style="top:89.14%">1</span>
        <span class="ytick" style="top:54.09%">10</span>
        <span class="ytick" style="top:19.04%">100</span>
        <div class="inner">
          <span class="hatch" style="clip-path:polygon(0% 100%, 0% 98.52%, 5.88% 95.24%, 11.76% 92.73%, 17.65% 89.92%, 23.53% 77.63%, 29.41% 75.44%, 35.29% 74.54%, 41.18% 70.65%, 47.06% 67.19%, 52.94% 56.73%, 58.82% 54.41%, 64.71% 50.45%, 70.59% 36.1%, 76.47% 23.28%, 82.35% 20.86%, 88.24% 19.28%, 94.12% 18.59%, 100% 18.01%, 100% 100%)"></span>
          <svg viewBox="0 0 100 100" preserveAspectRatio="none"><line class="bound" x1="17.65" y1="0" x2="17.65" y2="100"/><line class="bound" x1="47.06" y1="0" x2="47.06" y2="100"/><line class="bound" x1="70.59" y1="0" x2="70.59" y2="100"/><polyline class="line" points="0,98.52 5.88,95.24 11.76,92.73 17.65,89.92 23.53,77.63 29.41,75.44 35.29,74.54 41.18,70.65 47.06,67.19 52.94,56.73 58.82,54.41 64.71,50.45 70.59,36.1 76.47,23.28 82.35,20.86 88.24,19.28 94.12,18.59 100,18.01"/></svg>
          <span class="lab opt" style="left:35.29%;top:74.54%">2.61</span>
          <span class="lab opt" style="left:58.82%;top:54.41%">9.79</span>
          <span class="lab" style="left:100%;top:18.01%">107</span>
          <svg viewBox="0 0 100 100" preserveAspectRatio="none">
            <g><title>4 KiB: 0.54 ns</title><path class="dot" d="M0,98.52 h0"/><path class="dot in" d="M0,98.52 h0"/></g>
            <g><title>8 KiB: 0.67 ns</title><path class="dot" d="M5.88,95.24 h0"/><path class="dot in" d="M5.88,95.24 h0"/></g>
            <g><title>16 KiB: 0.79 ns</title><path class="dot" d="M11.76,92.73 h0"/><path class="dot in" d="M11.76,92.73 h0"/></g>
            <path class="dot key" d="M17.65,89.92 h0"><title>32 KiB: 0.95 ns</title></path>
            <g><title>64 KiB: 2.13 ns</title><path class="dot" d="M23.53,77.63 h0"/><path class="dot in" d="M23.53,77.63 h0"/></g>
            <g><title>128 KiB: 2.46 ns</title><path class="dot" d="M29.41,75.44 h0"/><path class="dot in" d="M29.41,75.44 h0"/></g>
            <g><title>256 KiB: 2.61 ns</title><path class="dot" d="M35.29,74.54 h0"/><path class="dot in" d="M35.29,74.54 h0"/></g>
            <g><title>512 KiB: 3.37 ns</title><path class="dot" d="M41.18,70.65 h0"/><path class="dot in" d="M41.18,70.65 h0"/></g>
            <path class="dot key" d="M47.06,67.19 h0"><title>1 MiB: 4.23 ns</title></path>
            <g><title>2 MiB: 8.41 ns</title><path class="dot" d="M52.94,56.73 h0"/><path class="dot in" d="M52.94,56.73 h0"/></g>
            <g><title>4 MiB: 9.79 ns</title><path class="dot" d="M58.82,54.41 h0"/><path class="dot in" d="M58.82,54.41 h0"/></g>
            <g><title>8 MiB: 12.7 ns</title><path class="dot" d="M64.71,50.45 h0"/><path class="dot in" d="M64.71,50.45 h0"/></g>
            <path class="dot key" d="M70.59,36.1 h0"><title>16 MiB: 32.6 ns</title></path>
            <g><title>32 MiB: 75.7 ns</title><path class="dot" d="M76.47,23.28 h0"/><path class="dot in" d="M76.47,23.28 h0"/></g>
            <g><title>64 MiB: 88.7 ns</title><path class="dot" d="M82.35,20.86 h0"/><path class="dot in" d="M82.35,20.86 h0"/></g>
            <g><title>128 MiB: 98.4 ns</title><path class="dot" d="M88.24,19.28 h0"/><path class="dot in" d="M88.24,19.28 h0"/></g>
            <g><title>256 MiB: 103 ns</title><path class="dot" d="M94.12,18.59 h0"/><path class="dot in" d="M94.12,18.59 h0"/></g>
            <g><title>512 MiB: 107 ns</title><path class="dot" d="M100,18.01 h0"/><path class="dot in" d="M100,18.01 h0"/></g>
          </svg>
        </div>
      </div>
      <span class="name title xtitle">size</span>
      <div class="xaxis"><span class="alt" style="left:0%">4 KiB</span><span class="few" style="left:17.65%">32 KiB</span><span class="alt" style="left:35.29%">256 KiB</span><span style="left:52.94%">2 MiB</span><span class="alt few" style="left:70.59%">16 MiB</span><span style="left:88.24%">128 MiB</span></div>
    </div>
  </div>
</figure>
<style>
  figure.sizes { color: var(--text); margin: 0 0 1.4rem; }
  figure.sizes .chart {
    border: 2px solid var(--text); padding: 1.1rem 0.8rem; box-sizing: border-box;
    container-type: inline-size;
  }
  figure.sizes .plot {
    max-width: 38rem; margin: 0 auto; font-size: var(--fs-body); line-height: 1.2;
    display: grid; grid-template-columns: 3.4rem 1fr;
    -webkit-print-color-adjust: exact; print-color-adjust: exact;
  }
  figure.sizes .name { font-family: var(--font-sc); white-space: nowrap; }
  figure.sizes .title { text-align: right; padding-right: 0.75rem; }
  figure.sizes .xtitle { padding-top: 0.5rem; }
  figure.sizes .top { position: relative; height: 1.7rem; margin: 0 1.5rem 0 calc(1.7rem + 2px); }
  figure.sizes .top span { position: absolute; bottom: 0.25rem; transform: translateX(-50%); }
  figure.sizes .area {
    position: relative; height: 12.7rem;
    border-left: 2px solid var(--text); border-bottom: 2px solid var(--text);
  }
  figure.sizes .ytick {
    position: absolute; right: 100%; margin-right: 2px; padding-right: 0.75rem;
    transform: translateY(-50%); white-space: nowrap;
  }
  figure.sizes .ytick::after {
    content: ""; position: absolute; right: 0; top: 50%; width: 0.4rem;
    border-top: 2px solid var(--text); margin-top: -1px;
  }
  figure.sizes .inner { position: absolute; top: 0; bottom: 0; left: 1.7rem; right: 1.5rem; }
  figure.sizes .hatch {
    position: absolute; top: 0; left: 0; width: 100%; height: 100%;
    background-image: repeating-linear-gradient(-45deg, var(--text) 0, var(--text) 0.5px, transparent 1.2px, transparent 6.3px, var(--text) 7px);
  }
  figure.sizes svg { position: absolute; top: 0; left: 0; width: 100%; height: 100%; overflow: visible; }
  figure.sizes .line { fill: none; stroke: var(--text); stroke-width: 2.5; stroke-linejoin: round; vector-effect: non-scaling-stroke; }
  figure.sizes .dot { fill: none; stroke: var(--text); stroke-width: 8; stroke-linecap: round; vector-effect: non-scaling-stroke; }
  figure.sizes .dot.in { stroke: var(--bg); stroke-width: 5; }
  figure.sizes .dot.key { stroke-width: 10; }
  figure.sizes .lab {
    position: absolute; transform: translate(-50%, -100%); margin-top: -0.5rem;
    background: var(--bg); padding: 0 0.15em; line-height: 1.1;
    white-space: nowrap; text-align: center;
  }
  figure.sizes .xaxis { position: relative; height: 2rem; margin: 0 1.5rem 0 calc(1.7rem + 2px); }
  figure.sizes .xaxis span { position: absolute; top: 0.5rem; transform: translateX(-50%); white-space: nowrap; }
  figure.sizes .bound { stroke: var(--text); stroke-width: 1.5; stroke-dasharray: 4 4; vector-effect: non-scaling-stroke; }
  @media (min-width: 861px) {
    figure.sizes figcaption { padding-top: 0; margin-top: -0.3rem; }
  }
  @container (max-width: 36.5rem) {
    figure.sizes .xaxis .alt { display: none; }
    figure.sizes .lab.opt { display: none; }
  }
  @container (max-width: 24rem) {
    figure.sizes .xaxis span { display: none; }
    figure.sizes .xaxis .few { display: inline; }
  }
</style>

The chart is a staircase, with a step at each cache size.  While the
list fits in L1d a node takes 0.79 ns, in L2 2.61 ns, in L3 9.79 ns,
and past 16 MiB every node is a trip to DRAM at 107 ns.

<br />

Reproduce it with the [benchmark](https://github.com/david-alvarez-rosa/CppPlayground/blob/main/dsa/cpu_caches.cpp).  Long live contiguous memory!

[^fn:1]: A picosecond is one
    trillionth of a second.
[^fn:2]: Adapted from Igor Ostrovsky's [Gallery of Processor Cache
    Effects](https://igoro.com/archive/gallery-of-processor-cache-effects/).
