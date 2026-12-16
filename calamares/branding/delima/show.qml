import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation

    function nextSlide() { presentation.goToNextSlide(); }

    Timer {
        id: advanceTimer
        interval: 6000
        running: presentation.activatedInCalamares
        repeat: true
        onTriggered: nextSlide()
    }

    Rectangle { anchors.fill: parent; color: "#0b1e46"; z: -1 }

    Slide {
        Image { id: bg1; source: "delima-wallpaper.png"; width: parent.width; height: parent.height
                fillMode: Image.PreserveAspectCrop; opacity: 0.55 }
        Text { anchors.centerIn: parent; width: parent.width * 0.8; color: "white"
               font.pixelSize: 26; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
               text: "Welcome to Delima OS<br/><br/><font size='3'>Magaan, mabilis, at pamilyar na parang Windows.</font>" }
    }
    Slide {
        Image { source: "delima-wallpaper.png"; width: parent.width; height: parent.height
                fillMode: Image.PreserveAspectCrop; opacity: 0.55 }
        Text { anchors.centerIn: parent; width: parent.width * 0.8; color: "white"
               font.pixelSize: 22; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
               text: "Office, Photo Editor, Paint, Video Editor, Music Player, Audio Editor, Camera at Delima Zip — naka-install na lahat." }
    }
    Slide {
        Image { source: "delima-wallpaper.png"; width: parent.width; height: parent.height
                fillMode: Image.PreserveAspectCrop; opacity: 0.55 }
        Text { anchors.centerIn: parent; width: parent.width * 0.8; color: "white"
               font.pixelSize: 22; wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
               text: "Pwede ring patakbuhin ang maraming Windows .exe apps gamit ang Wine.<br/>Shortcuts: Windows key = Start, Win+E = File Explorer, Win+D = Desktop." }
    }

    function onActivate() { presentation.currentSlide = 0; }
    function onLeave() { }
}
