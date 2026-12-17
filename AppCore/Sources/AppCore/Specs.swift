import EssComponent
import MetronomeComponent
import NewtonComponent
import SwiftBaseComponents
import TributariesKit
import TributariesUI

/// Every factory the app serves, all showing their surfaces on `surfaces`.
@MainActor
public func makeAppSpecs(surfaces: any SurfaceHost) -> [FactorySpec] {
    [
        makeNewtonSpec(surfaces: surfaces),
        makeMetronomeSpec(surfaces: surfaces),
        makeEssSpec(surfaces: surfaces),
    ] + makeSwiftBaseSpecs(surfaces: surfaces)
}
