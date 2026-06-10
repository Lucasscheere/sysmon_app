// Package model defines the core domain types for the metrics server.
package model

// Metrics holds a snapshot of all system resource usage at a single point in time.
type Metrics struct {
	CPU         CPUMetrics         `json:"cpu"`
	RAM         RAMMetrics         `json:"ram"`
	GPU         GPUMetrics         `json:"gpu"`
	VRAM        VRAMMetrics        `json:"vram"`
	Disk        DiskMetrics        `json:"disk"`
	Network     NetworkMetrics     `json:"network"`
	Temperature TemperatureMetrics `json:"temperature"`
}

// CPUMetrics contains CPU usage percentage (0–100).
type CPUMetrics struct {
	UsagePercent float64 `json:"usage_percent"`
}

// RAMMetrics contains memory statistics in megabytes and usage percentage.
type RAMMetrics struct {
	UsedMB       float64 `json:"used_mb"`
	TotalMB      float64 `json:"total_mb"`
	UsagePercent float64 `json:"usage_percent"`
}

// GPUMetrics contains GPU compute usage percentage.
// UsagePercent is 0 when no compatible GPU is detected.
type GPUMetrics struct {
	UsagePercent float64 `json:"usage_percent"`
	Available    bool    `json:"available"`
}

// VRAMMetrics contains GPU memory statistics in megabytes and usage percentage.
type VRAMMetrics struct {
	UsedMB       float64 `json:"used_mb"`
	TotalMB      float64 `json:"total_mb"`
	UsagePercent float64 `json:"usage_percent"`
	Available    bool    `json:"available"`
}

// DiskMetrics contains disk I/O rates in KB/s.
type DiskMetrics struct {
	ReadKBps  float64 `json:"read_kbps"`
	WriteKBps float64 `json:"write_kbps"`
}

// NetworkMetrics contains network I/O rates in KB/s.
type NetworkMetrics struct {
	RecvKBps float64 `json:"recv_kbps"`
	SentKBps float64 `json:"sent_kbps"`
}

// TemperatureMetrics contains CPU temperature in Celsius.
// Value is 0 when sensors are not accessible.
type TemperatureMetrics struct {
	CPUCelsius float64 `json:"cpu_celsius"`
	Available  bool    `json:"available"`
}
