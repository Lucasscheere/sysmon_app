// Package collector defines the Collector interface and its Linux implementation.
package collector

import "github.com/sysmon/server/internal/model"

// Collector is the interface that every platform-specific implementation must satisfy.
// It follows the Dependency Inversion principle: the handler layer depends on this
// abstraction, not on any concrete reader.
type Collector interface {
	Collect() (model.Metrics, error)
}
