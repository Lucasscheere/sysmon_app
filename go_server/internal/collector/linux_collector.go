package collector

import (
	"bufio"
	"fmt"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/sysmon/server/internal/model"
)

// linuxCollector implements Collector for Linux using /proc and sysfs.
// It keeps previous samples for CPU and Disk/Network delta calculations.
type linuxCollector struct {
	mu sync.Mutex

	// CPU delta state
	prevCPUTotal uint64
	prevCPUIdle  uint64

	// Disk delta state
	prevDiskRead  uint64
	prevDiskWrite uint64
	prevDiskTime  time.Time

	// Network delta state
	prevNetRecv uint64
	prevNetSent uint64
	prevNetTime time.Time
}

// NewLinuxCollector returns a Collector backed by Linux kernel interfaces.
func NewLinuxCollector() Collector {
	c := &linuxCollector{prevDiskTime: time.Now(), prevNetTime: time.Now()}
	// Prime the CPU counters so the first real call returns a meaningful value.
	c.primeCPU()
	return c
}

// Collect gathers all metrics in a single pass and returns them as a snapshot.
func (c *linuxCollector) Collect() (model.Metrics, error) {
	c.mu.Lock()
	defer c.mu.Unlock()

	cpu, err := c.collectCPU()
	if err != nil {
		return model.Metrics{}, fmt.Errorf("cpu: %w", err)
	}

	ram, err := c.collectRAM()
	if err != nil {
		return model.Metrics{}, fmt.Errorf("ram: %w", err)
	}

	gpu := c.collectGPU()
	vram := c.collectVRAM()
	disk := c.collectDisk()
	net := c.collectNetwork()
	temp := c.collectTemperature()

	return model.Metrics{
		CPU:         cpu,
		RAM:         ram,
		GPU:         gpu,
		VRAM:        vram,
		Disk:        disk,
		Network:     net,
		Temperature: temp,
	}, nil
}

// ── CPU ──────────────────────────────────────────────────────────────────────

func (c *linuxCollector) primeCPU() {
	total, idle, _ := readCPUStat()
	c.prevCPUTotal = total
	c.prevCPUIdle = idle
}

func (c *linuxCollector) collectCPU() (model.CPUMetrics, error) {
	total, idle, err := readCPUStat()
	if err != nil {
		return model.CPUMetrics{}, err
	}

	diffTotal := total - c.prevCPUTotal
	diffIdle := idle - c.prevCPUIdle
	c.prevCPUTotal = total
	c.prevCPUIdle = idle

	if diffTotal == 0 {
		return model.CPUMetrics{UsagePercent: 0}, nil
	}

	usage := float64(diffTotal-diffIdle) / float64(diffTotal) * 100
	return model.CPUMetrics{UsagePercent: clamp(usage, 0, 100)}, nil
}

// readCPUStat parses the first line of /proc/stat and returns (total, idle).
func readCPUStat() (total, idle uint64, err error) {
	f, err := os.Open("/proc/stat")
	if err != nil {
		return 0, 0, err
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := scanner.Text()
		if !strings.HasPrefix(line, "cpu ") {
			continue
		}
		fields := strings.Fields(line)[1:] // skip "cpu" label
		vals := make([]uint64, len(fields))
		for i, s := range fields {
			vals[i], _ = strconv.ParseUint(s, 10, 64)
		}
		// fields: user nice system idle iowait irq softirq steal guest guest_nice
		if len(vals) < 4 {
			return 0, 0, fmt.Errorf("unexpected /proc/stat format")
		}
		for _, v := range vals {
			total += v
		}
		idle = vals[3] // idle + iowait
		if len(vals) > 4 {
			idle += vals[4]
		}
		return total, idle, nil
	}
	return 0, 0, fmt.Errorf("/proc/stat: cpu line not found")
}

// ── RAM ──────────────────────────────────────────────────────────────────────

func (c *linuxCollector) collectRAM() (model.RAMMetrics, error) {
	f, err := os.Open("/proc/meminfo")
	if err != nil {
		return model.RAMMetrics{}, err
	}
	defer f.Close()

	var totalKB, availableKB uint64
	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		line := scanner.Text()
		fields := strings.Fields(line)
		if len(fields) < 2 {
			continue
		}
		val, _ := strconv.ParseUint(fields[1], 10, 64)
		switch fields[0] {
		case "MemTotal:":
			totalKB = val
		case "MemAvailable:":
			availableKB = val
		}
	}

	if totalKB == 0 {
		return model.RAMMetrics{}, fmt.Errorf("/proc/meminfo: MemTotal not found")
	}

	usedKB := totalKB - availableKB
	totalMB := float64(totalKB) / 1024
	usedMB := float64(usedKB) / 1024
	pct := usedMB / totalMB * 100

	return model.RAMMetrics{
		UsedMB:       usedMB,
		TotalMB:      totalMB,
		UsagePercent: clamp(pct, 0, 100),
	}, nil
}

// ── GPU (NVIDIA via nvidia-smi, AMD via sysfs) ───────────────────────────────

func (c *linuxCollector) collectGPU() model.GPUMetrics {
	// Try NVIDIA first.
	if out, err := runCmd("nvidia-smi", "--query-gpu=utilization.gpu", "--format=csv,noheader,nounits"); err == nil {
		if v, err := strconv.ParseFloat(strings.TrimSpace(out), 64); err == nil {
			return model.GPUMetrics{UsagePercent: clamp(v, 0, 100), Available: true}
		}
	}
	// Try AMD sysfs.
	if raw, err := os.ReadFile("/sys/class/drm/card0/device/gpu_busy_percent"); err == nil {
		if v, err := strconv.ParseFloat(strings.TrimSpace(string(raw)), 64); err == nil {
			return model.GPUMetrics{UsagePercent: clamp(v, 0, 100), Available: true}
		}
	}
	return model.GPUMetrics{Available: false}
}

// ── VRAM ─────────────────────────────────────────────────────────────────────

func (c *linuxCollector) collectVRAM() model.VRAMMetrics {
	// NVIDIA.
	if out, err := runCmd("nvidia-smi", "--query-gpu=memory.used,memory.total", "--format=csv,noheader,nounits"); err == nil {
		parts := strings.Split(strings.TrimSpace(out), ",")
		if len(parts) == 2 {
			used, e1 := strconv.ParseFloat(strings.TrimSpace(parts[0]), 64)
			total, e2 := strconv.ParseFloat(strings.TrimSpace(parts[1]), 64)
			if e1 == nil && e2 == nil && total > 0 {
				return model.VRAMMetrics{
					UsedMB:       used,
					TotalMB:      total,
					UsagePercent: clamp(used/total*100, 0, 100),
					Available:    true,
				}
			}
		}
	}
	// AMD sysfs (values are in bytes).
	usedRaw, e1 := os.ReadFile("/sys/class/drm/card0/device/mem_info_vram_used")
	totalRaw, e2 := os.ReadFile("/sys/class/drm/card0/device/mem_info_vram_total")
	if e1 == nil && e2 == nil {
		used, _ := strconv.ParseFloat(strings.TrimSpace(string(usedRaw)), 64)
		total, _ := strconv.ParseFloat(strings.TrimSpace(string(totalRaw)), 64)
		if total > 0 {
			usedMB := used / (1024 * 1024)
			totalMB := total / (1024 * 1024)
			return model.VRAMMetrics{
				UsedMB:       usedMB,
				TotalMB:      totalMB,
				UsagePercent: clamp(usedMB/totalMB*100, 0, 100),
				Available:    true,
			}
		}
	}
	return model.VRAMMetrics{Available: false}
}

// ── Disk I/O ──────────────────────────────────────────────────────────────────

func (c *linuxCollector) collectDisk() model.DiskMetrics {
	read, write, err := readDiskStat()
	if err != nil {
		return model.DiskMetrics{}
	}

	now := time.Now()
	elapsed := now.Sub(c.prevDiskTime).Seconds()
	if elapsed <= 0 {
		elapsed = 1
	}

	// Values in /proc/diskstats are in 512-byte sectors.
	readKBps := float64(read-c.prevDiskRead) * 512 / 1024 / elapsed
	writeKBps := float64(write-c.prevDiskWrite) * 512 / 1024 / elapsed

	c.prevDiskRead = read
	c.prevDiskWrite = write
	c.prevDiskTime = now

	return model.DiskMetrics{
		ReadKBps:  max0(readKBps),
		WriteKBps: max0(writeKBps),
	}
}

// readDiskStat returns cumulative (readSectors, writeSectors) from /proc/diskstats,
// summing across all physical disks (sd*, nvme*, vd*).
func readDiskStat() (read, write uint64, err error) {
	f, err := os.Open("/proc/diskstats")
	if err != nil {
		return 0, 0, err
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	for scanner.Scan() {
		fields := strings.Fields(scanner.Text())
		if len(fields) < 14 {
			continue
		}
		name := fields[2]
		// Only count full devices, not partitions (sda, not sda1).
		if !isPhysicalDisk(name) {
			continue
		}
		r, _ := strconv.ParseUint(fields[5], 10, 64)
		w, _ := strconv.ParseUint(fields[9], 10, 64)
		read += r
		write += w
	}
	return read, write, nil
}

func isPhysicalDisk(name string) bool {
	prefixes := []string{"sd", "nvme", "vd", "hd", "mmcblk"}
	for _, p := range prefixes {
		if strings.HasPrefix(name, p) {
			// Exclude partition entries (sda1, nvme0n1p1, etc.)
			suffix := name[len(p):]
			if !strings.ContainsAny(suffix, "p0123456789") || strings.HasPrefix(name, "nvme") {
				return true
			}
		}
	}
	return false
}

// ── Network I/O ───────────────────────────────────────────────────────────────

func (c *linuxCollector) collectNetwork() model.NetworkMetrics {
	recv, sent, err := readNetStat()
	if err != nil {
		return model.NetworkMetrics{}
	}

	now := time.Now()
	elapsed := now.Sub(c.prevNetTime).Seconds()
	if elapsed <= 0 {
		elapsed = 1
	}

	recvKBps := float64(recv-c.prevNetRecv) / 1024 / elapsed
	sentKBps := float64(sent-c.prevNetSent) / 1024 / elapsed

	c.prevNetRecv = recv
	c.prevNetSent = sent
	c.prevNetTime = now

	return model.NetworkMetrics{
		RecvKBps: max0(recvKBps),
		SentKBps: max0(sentKBps),
	}
}

// readNetStat returns cumulative (recvBytes, sentBytes) from /proc/net/dev,
// summing across all non-loopback interfaces.
func readNetStat() (recv, sent uint64, err error) {
	f, err := os.Open("/proc/net/dev")
	if err != nil {
		return 0, 0, err
	}
	defer f.Close()

	scanner := bufio.NewScanner(f)
	// Skip two header lines.
	scanner.Scan()
	scanner.Scan()

	for scanner.Scan() {
		line := scanner.Text()
		parts := strings.SplitN(strings.TrimSpace(line), ":", 2)
		if len(parts) != 2 {
			continue
		}
		iface := strings.TrimSpace(parts[0])
		if iface == "lo" {
			continue
		}
		fields := strings.Fields(parts[1])
		if len(fields) < 9 {
			continue
		}
		r, _ := strconv.ParseUint(fields[0], 10, 64)
		s, _ := strconv.ParseUint(fields[8], 10, 64)
		recv += r
		sent += s
	}
	return recv, sent, nil
}

// ── Temperature ───────────────────────────────────────────────────────────────

func (c *linuxCollector) collectTemperature() model.TemperatureMetrics {
	// Try common hwmon paths for CPU temperature.
	paths := []string{
		"/sys/class/thermal/thermal_zone0/temp",
		"/sys/class/hwmon/hwmon0/temp1_input",
		"/sys/class/hwmon/hwmon1/temp1_input",
		"/sys/class/hwmon/hwmon2/temp1_input",
	}
	for _, p := range paths {
		raw, err := os.ReadFile(p)
		if err != nil {
			continue
		}
		v, err := strconv.ParseFloat(strings.TrimSpace(string(raw)), 64)
		if err != nil {
			continue
		}
		// Values are in millidegrees Celsius.
		return model.TemperatureMetrics{CPUCelsius: v / 1000, Available: true}
	}
	return model.TemperatureMetrics{Available: false}
}

// ── Helpers ───────────────────────────────────────────────────────────────────

func clamp(v, min, max float64) float64 {
	if v < min {
		return min
	}
	if v > max {
		return max
	}
	return v
}

func max0(v float64) float64 {
	if v < 0 {
		return 0
	}
	return v
}

func runCmd(name string, args ...string) (string, error) {
	out, err := exec.Command(name, args...).Output()
	if err != nil {
		return "", err
	}
	return string(out), nil
}
