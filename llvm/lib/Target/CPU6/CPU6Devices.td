//===---------------------------------------------------------------------===//
// CPU6 Device Definitions
//===---------------------------------------------------------------------===//

// A target needs at least one processor. CPU6 has one and no features.
def : Processor<"CPU6", NoItineraries, []>;
