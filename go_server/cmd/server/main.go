// Command server starts the sysmon metrics HTTP server.
package main

import (
	"context"
	"flag"
	"log"
	"net/http"
	"os"
	"os/signal"
	"syscall"
	"time"

	"github.com/sysmon/server/internal/collector"
	"github.com/sysmon/server/internal/handler"
)

func main() {
	port := flag.String("port", "7070", "HTTP port to listen on")
	flag.Parse()

	col := collector.NewLinuxCollector()

	mux := http.NewServeMux()
	mux.Handle("/metrics", handler.NewMetricsHandler(col))
	mux.Handle("/health", &handler.HealthHandler{})

	srv := &http.Server{
		Addr:         "127.0.0.1:" + *port,
		Handler:      mux,
		ReadTimeout:  5 * time.Second,
		WriteTimeout: 5 * time.Second,
	}

	// Graceful shutdown on SIGTERM / SIGINT.
	stop := make(chan os.Signal, 1)
	signal.Notify(stop, syscall.SIGTERM, syscall.SIGINT)

	go func() {
		log.Printf("sysmon-server listening on %s", srv.Addr)
		if err := srv.ListenAndServe(); err != nil && err != http.ErrServerClosed {
			log.Fatalf("listen: %v", err)
		}
	}()

	<-stop
	log.Println("shutting down…")

	ctx, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()

	if err := srv.Shutdown(ctx); err != nil {
		log.Printf("shutdown error: %v", err)
	}
}
