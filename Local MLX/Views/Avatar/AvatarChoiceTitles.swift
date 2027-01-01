import SwiftUI

// The spoken name of each choice in the avatar studio.

extension AvatarStyle.HeadShape {
    var title: Text {
        switch self {
        case .soft: Text("Soft")
        case .round: Text("Round")
        case .square: Text("Square")
        case .dome: Text("Dome")
        case .hexagon: Text("Hexagon")
        }
    }
}

extension AvatarStyle.Eyes {
    var title: Text {
        switch self {
        case .pill: Text("Capsule")
        case .round: Text("Round")
        case .square: Text("Square")
        case .happy: Text("Happy")
        case .ring: Text("Rings")
        case .heart: Text("Hearts")
        case .wink: Text("Wink")
        }
    }
}

extension AvatarStyle.Mouth {
    var title: Text {
        switch self {
        case .line: Text("Line")
        case .smile: Text("Smile")
        case .grin: Text("Grin")
        case .open: Text("Surprised")
        case .cat: Text("Cat")
        case .none: Text("None")
        }
    }
}

extension AvatarStyle.Antenna {
    var title: Text {
        switch self {
        case .single: Text("Single")
        case .double: Text("Double")
        case .bolt: Text("Bolt")
        case .loop: Text("Loop")
        case .sprout: Text("Sprout")
        case .none: Text("None")
        }
    }
}

extension AvatarStyle.Ears {
    var title: Text {
        switch self {
        case .capsule: Text("Capsule")
        case .round: Text("Round")
        case .cat: Text("Cat")
        case .fins: Text("Fins")
        case .bars: Text("Bars")
        case .none: Text("None")
        }
    }
}

extension AvatarStyle.Cheeks {
    var title: Text {
        switch self {
        case .none: Text("None")
        case .blush: Text("Blush")
        case .freckles: Text("Freckles")
        }
    }
}

extension AvatarStyle.Accessory {
    var title: Text {
        switch self {
        case .none: Text("None")
        case .glasses: Text("Glasses")
        case .sunglasses: Text("Sunglasses")
        case .monocle: Text("Monocle")
        case .headphones: Text("Headphones")
        case .cap: Text("Baseball Cap")
        case .crown: Text("Crown")
        case .halo: Text("Halo")
        case .flower: Text("Flower")
        case .bowTie: Text("Bow Tie")
        }
    }
}
