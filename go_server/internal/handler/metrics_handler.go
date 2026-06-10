// Package handler contains the HTTP presentation layer.
// Handlers are intentionally thin: they delegate all business logic to the Collector.
package handler

import (
	"encoding/json"
	"log"
	"net/http"

	"github.com/sysmon/server/internal/collector"
)

// MetricsHandler handles GET /metrics requests.
type MetricsHandler struct {
	collector collector.Collector
}

// NewMetricsHandler constructs a MetricsHandler with the given Collector.
func NewMetricsHandler(c collector.Collector) *MetricsHandler {
	return &MetricsHandler{collector: c}
}

// ServeHTTP implements http.Handler.
func (h *MetricsHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodGet {
		http.Error(w, "method not allowed", http.StatusMethodNotAllowed)
		return
	}

	metrics, err := h.collector.Collect()
	if err != nil {
		log.Printf("collect error: %v", err)
		http.Error(w, "internal server error", http.StatusInternalServerError)
		return
	}

	w.Header().Set("Content-Type", "application/json")
	w.Header().Set("Access-Control-Allow-Origin", "*")

	if err := json.NewEncoder(w).Encode(metrics); err != nil {
		log.Printf("encode error: %v", err)
	}
}

// HealthHandler handles GET /health requests used by Flutter to detect readiness.
type HealthHandler struct{}

func (h *HealthHandler) ServeHTTP(w http.ResponseWriter, r *http.Request) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(http.StatusOK)
	w.Write([]byte(`{"status":"ok"}`)) //nolint:errcheck
}
