package netstack

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"testing"

	tun "github.com/sagernet/sing-tun"
)

// Protocol fixtures are independent literals. The tested implementation is the
// byte-identical original0804 device_pairing.go, supplied by the bounded runner.
var pairingForwardFixture = []byte("RPPairing")
var pairingXMLFixture = []byte("<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<!DOCTYPE plist")

func pairingWire(payload []byte) []byte {
	frame := make([]byte, 4+len(payload))
	binary.BigEndian.PutUint32(frame[:4], uint32(len(payload)))
	copy(frame[4:], payload)
	return frame
}

func action(t *testing.T, got, want tun.InspectAction) {
	t.Helper()
	if got != want {
		t.Fatalf("original inspector action=%v; expected=%v", got, want)
	}
}

func TestForwardPairingRejectsAtEverySplit(t *testing.T) {
	for split := 0; split <= len(pairingForwardFixture); split++ {
		t.Run(fmt.Sprintf("split_%02d", split), func(t *testing.T) {
			inspector := newDevicePairingInspector()
			first := inspector.InspectForward(pairingForwardFixture[:split])
			if split == len(pairingForwardFixture) {
				action(t, first, tun.InspectReject)
				return
			}
			action(t, first, tun.InspectContinue)
			action(t, inspector.InspectForward(pairingForwardFixture[split:]), tun.InspectReject)
		})
	}
}

func TestReverseLockdownRejectsAtEverySplit(t *testing.T) {
	frame := pairingWire(pairingXMLFixture)
	for split := 0; split <= len(frame); split++ {
		t.Run(fmt.Sprintf("split_%02d", split), func(t *testing.T) {
			inspector := newDevicePairingInspector()
			action(t, inspector.InspectForward([]byte("unrelated request")), tun.InspectContinue)
			first := inspector.InspectReverse(frame[:split])
			if split == len(frame) {
				action(t, first, tun.InspectReject)
				return
			}
			action(t, first, tun.InspectContinue)
			action(t, inspector.InspectReverse(frame[split:]), tun.InspectReject)
		})
	}
}

func TestSingleByteFragmentsPreserveSignatures(t *testing.T) {
	for _, direction := range []string{"forward", "reverse"} {
		t.Run(direction, func(t *testing.T) {
			inspector := newDevicePairingInspector()
			payload := pairingForwardFixture
			inspect := inspector.InspectForward
			if direction == "reverse" {
				payload = pairingWire(pairingXMLFixture)
				inspect = inspector.InspectReverse
			}
			for index, value := range payload {
				want := tun.InspectContinue
				if index == len(payload)-1 {
					want = tun.InspectReject
				}
				action(t, inspect([]byte{value}), want)
			}
		})
	}
}

func TestUnrelatedTrafficWaitsForBothDirections(t *testing.T) {
	for _, reverseFirst := range []bool{false, true} {
		t.Run(fmt.Sprintf("reverse_first_%t", reverseFirst), func(t *testing.T) {
			inspector := newDevicePairingInspector()
			forward, reverse := []byte("GET /fixture HTTP/1.1\r\n"), []byte("HTTP/1.1 200 OK\r\n")
			if reverseFirst {
				action(t, inspector.InspectReverse(reverse), tun.InspectContinue)
				action(t, inspector.InspectForward(forward), tun.InspectAccept)
			} else {
				action(t, inspector.InspectForward(forward), tun.InspectContinue)
				action(t, inspector.InspectReverse(reverse), tun.InspectAccept)
			}
		})
	}
}

func TestPartialSignaturesAndEmptyChunksRemainUndecided(t *testing.T) {
	inspector := newDevicePairingInspector()
	for range 8 {
		action(t, inspector.InspectForward(nil), tun.InspectContinue)
		action(t, inspector.InspectReverse([]byte{}), tun.InspectContinue)
	}
	action(t, inspector.InspectForward([]byte("RPPair")), tun.InspectContinue)
	action(t, inspector.InspectReverse(pairingWire(pairingXMLFixture)[:10]), tun.InspectContinue)
	action(t, inspector.InspectForward(nil), tun.InspectContinue)
	action(t, inspector.InspectReverse(nil), tun.InspectContinue)
}

func TestGenericXMLPrefixAloneDoesNotReject(t *testing.T) {
	inspector := newDevicePairingInspector()
	action(t, inspector.InspectForward([]byte("unrelated request")), tun.InspectContinue)
	action(t, inspector.InspectReverse(pairingWire([]byte("<?xml"))), tun.InspectContinue)
}

func TestLegacyBinaryAndDifferentXMLDoNotMatchCurrentSignature(t *testing.T) {
	fixtures := map[string][]byte{
		"binary_plist": []byte("bplist00fixture"),
		"different_XML_declaration": []byte("<?xml version='1.0' encoding='UTF-8'?>\n<!DOCTYPE plist"),
		"unrelated_payload": []byte("plain response fixture"),
	}
	for name, payload := range fixtures {
		t.Run(name, func(t *testing.T) {
			inspector := newDevicePairingInspector()
			action(t, inspector.InspectForward([]byte("unrelated request")), tun.InspectContinue)
			action(t, inspector.InspectReverse(pairingWire(payload)), tun.InspectAccept)
		})
	}
}

func TestSignaturesAreDirectionAndOffsetSpecific(t *testing.T) {
	fixtures := map[string][2][]byte{
		"XML_on_forward": {pairingWire(pairingXMLFixture), []byte("unrelated response")},
		"RPPairing_on_reverse": {[]byte("unrelated request"), pairingWire(pairingForwardFixture)},
		"XML_without_length_field": {[]byte("unrelated request"), pairingXMLFixture},
	}
	for name, pair := range fixtures {
		t.Run(name, func(t *testing.T) {
			inspector := newDevicePairingInspector()
			action(t, inspector.InspectForward(pair[0]), tun.InspectContinue)
			action(t, inspector.InspectReverse(pair[1]), tun.InspectAccept)
		})
	}
}

func TestMismatchAfterPartialPrefixAcceptsUnrelatedTraffic(t *testing.T) {
	inspector := newDevicePairingInspector()
	action(t, inspector.InspectForward([]byte("RPPair")), tun.InspectContinue)
	action(t, inspector.InspectForward([]byte("X")), tun.InspectContinue)
	action(t, inspector.InspectReverse([]byte("unrelated response")), tun.InspectAccept)
}

func TestLargeFiniteChunksDoNotPanicOrHideLeadingSignatures(t *testing.T) {
	padding := bytes.Repeat([]byte{'z'}, 16*1024)
	t.Run("unrelated", func(t *testing.T) {
		inspector := newDevicePairingInspector()
		action(t, inspector.InspectForward(padding), tun.InspectContinue)
		action(t, inspector.InspectReverse(padding), tun.InspectAccept)
	})
	t.Run("forward_signature", func(t *testing.T) {
		inspector := newDevicePairingInspector()
		action(t, inspector.InspectForward(append(bytes.Clone(pairingForwardFixture), padding...)), tun.InspectReject)
	})
	t.Run("reverse_signature", func(t *testing.T) {
		inspector := newDevicePairingInspector()
		action(t, inspector.InspectReverse(append(pairingWire(pairingXMLFixture), padding...)), tun.InspectReject)
	})
}

func TestInterleavedDirectionsPreservePendingDetection(t *testing.T) {
	inspector := newDevicePairingInspector()
	action(t, inspector.InspectForward([]byte("RPP")), tun.InspectContinue)
	action(t, inspector.InspectReverse([]byte("unrelated response")), tun.InspectContinue)
	action(t, inspector.InspectForward([]byte("airing")), tun.InspectReject)
}

func TestExcludedDirectionsDoNotRestartOnLaterPayload(t *testing.T) {
	inspector := newDevicePairingInspector()
	action(t, inspector.InspectForward([]byte("unrelated request")), tun.InspectContinue)
	action(t, inspector.InspectReverse([]byte("unrelated response")), tun.InspectAccept)
	action(t, inspector.InspectForward(pairingForwardFixture), tun.InspectAccept)
	action(t, inspector.InspectReverse(pairingWire(pairingXMLFixture)), tun.InspectAccept)
}
