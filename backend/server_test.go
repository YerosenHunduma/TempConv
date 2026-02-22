package main

import (
	"context"
	"math"
	"testing"

	pb "tempconv/backend/gen"
)

const epsilon = 1e-6

func almostEqual(a, b float64) bool {
	return math.Abs(a-b) < epsilon
}

func TestCelsiusToFahrenheit(t *testing.T) {
	s := &server{}
	tests := []struct {
		name     string
		celsius  float64
		expected float64
	}{
		{"freezing point", 0, 32},
		{"boiling point", 100, 212},
		{"body temperature", 37, 98.6},
		{"absolute zero", -273.15, -459.67},
		{"negative", -40, -40},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			resp, err := s.CelsiusToFahrenheit(context.Background(), &pb.CelsiusRequest{Celsius: tc.celsius})
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if !almostEqual(resp.Fahrenheit, tc.expected) {
				t.Errorf("CelsiusToFahrenheit(%v) = %v, want %v", tc.celsius, resp.Fahrenheit, tc.expected)
			}
		})
	}
}

func TestFahrenheitToCelsius(t *testing.T) {
	s := &server{}
	tests := []struct {
		name       string
		fahrenheit float64
		expected   float64
	}{
		{"freezing point", 32, 0},
		{"boiling point", 212, 100},
		{"body temperature", 98.6, 37},
		{"absolute zero", -459.67, -273.15},
		{"negative", -40, -40},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			resp, err := s.FahrenheitToCelsius(context.Background(), &pb.FahrenheitRequest{Fahrenheit: tc.fahrenheit})
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if !almostEqual(resp.Celsius, tc.expected) {
				t.Errorf("FahrenheitToCelsius(%v) = %v, want %v", tc.fahrenheit, resp.Celsius, tc.expected)
			}
		})
	}
}

// TestRoundTrip verifies that C→F→C round-trips are lossless.
func TestRoundTrip(t *testing.T) {
	s := &server{}
	inputs := []float64{0, 100, -40, 37, -273.15, 1000}
	for _, c := range inputs {
		fResp, _ := s.CelsiusToFahrenheit(context.Background(), &pb.CelsiusRequest{Celsius: c})
		cResp, _ := s.FahrenheitToCelsius(context.Background(), &pb.FahrenheitRequest{Fahrenheit: fResp.Fahrenheit})
		if !almostEqual(cResp.Celsius, c) {
			t.Errorf("round-trip for %v°C failed: got %v", c, cResp.Celsius)
		}
	}
}
