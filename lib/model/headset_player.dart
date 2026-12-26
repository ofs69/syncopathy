/// The player used in a VR headset.
///
/// One or none, because each is a server of its own that shares the library:
/// a second one would be left open to the network with nobody using it, and
/// two headsets would take turns moving the same device.
enum HeadsetPlayer { none, hereSphere, videoFrameVr }
