// pkiota-controller keeps the thumbprint tables of the Pk-IOTA P4 switches
// equal to the certificates issued (and not revoked) on the IOTA ledger, and
// serves a web GUI. See controller/README.md.
package main

import (
	"context"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"syscall"

	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/config"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/ctl"
	"github.com/UniboSecurityResearch/Pk-IOTA/controller/internal/gui"
)

func main() {
	path := flag.String("config", "pkiota-controller.yml", "configuration file")
	check := flag.Bool("check", false, "check the configuration and exit")
	verbose := flag.Bool("v", false, "debug logging")
	flag.Parse()

	level := slog.LevelInfo
	if *verbose {
		level = slog.LevelDebug
	}
	log := slog.New(slog.NewTextHandler(os.Stderr, &slog.HandlerOptions{Level: level}))

	cfg, err := config.Load(*path)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%s: %v\n", *path, err)
		os.Exit(2)
	}
	c, err := ctl.New(cfg, log)
	if err != nil {
		fmt.Fprintf(os.Stderr, "%s: %v\n", *path, err)
		os.Exit(2)
	}
	var g *gui.Server
	if cfg.GUI.Listen != "off" {
		if g, err = gui.New(cfg.GUI, c, log); err != nil {
			fmt.Fprintf(os.Stderr, "gui: %v\n", err)
			os.Exit(2)
		}
	}
	if *check {
		fmt.Println("configuration OK")
		return
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()
	if g != nil {
		go func() {
			if err := g.Serve(ctx); err != nil {
				log.Error("gui", "err", err)
				stop()
			}
		}()
	}
	if err := c.Run(ctx); err != nil {
		log.Error("stopped", "err", err)
		os.Exit(1)
	}
}
