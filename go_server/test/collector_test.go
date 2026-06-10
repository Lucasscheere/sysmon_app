package collector_test

import (
	"testing"

	"github.com/sysmon/server/internal/collector"
)

// TestLinuxCollectorCollect verifies that Collect returns a non-error result
// with plausible percentage values on a Linux host.
func TestLinuxCollectorCollect(t *testing.T) {
	t.Parallel()

	c := collector.NewLinuxCollector()
	metrics, err := c.Collect()
	if err != nil {
		t.Fatalf("Collect() returned unexpected error: %v", err)
	}

	if metrics.CPU.UsagePercent < 0 || metrics.CPU.UsagePercent > 100 {
		t.Errorf("CPU usage out of range: %f", metrics.CPU.UsagePercent)
	}

	if metrics.RAM.UsagePercent < 0 || metrics.RAM.UsagePercent > 100 {
		t.Errorf("RAM usage out of range: %f", metrics.RAM.UsagePercent)
	}

	if metrics.RAM.TotalMB <= 0 {
		t.Errorf("RAM total should be positive, got %f", metrics.RAM.TotalMB)
	}
}

// TestLinuxCollectorIdempotent calls Collect twice and verifies that neither
// call panics and that the second produces a valid snapshot.
func TestLinuxCollectorIdempotent(t *testing.T) {
	t.Parallel()

	c := collector.NewLinuxCollector()
	if _, err := c.Collect(); err != nil {
		t.Fatalf("first Collect() failed: %v", err)
	}
	m, err := c.Collect()
	if err != nil {
		t.Fatalf("second Collect() failed: %v", err)
	}
	if m.CPU.UsagePercent < 0 || m.CPU.UsagePercent > 100 {
		t.Errorf("CPU out of range on second call: %f", m.CPU.UsagePercent)
	}
}
