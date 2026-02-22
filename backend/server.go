package main

import (
	"context"

	pb "tempconv/backend/gen"
)

// server implements the TempConverterServer gRPC interface.
type server struct {
	pb.UnimplementedTempConverterServer
}

// CelsiusToFahrenheit converts a Celsius temperature to Fahrenheit.
// Formula: F = C × 9/5 + 32
func (s *server) CelsiusToFahrenheit(_ context.Context, req *pb.CelsiusRequest) (*pb.FahrenheitResponse, error) {
	f := req.Celsius*9.0/5.0 + 32.0
	return &pb.FahrenheitResponse{Fahrenheit: f}, nil
}

// FahrenheitToCelsius converts a Fahrenheit temperature to Celsius.
// Formula: C = (F − 32) × 5/9
func (s *server) FahrenheitToCelsius(_ context.Context, req *pb.FahrenheitRequest) (*pb.CelsiusResponse, error) {
	c := (req.Fahrenheit - 32.0) * 5.0 / 9.0
	return &pb.CelsiusResponse{Celsius: c}, nil
}
