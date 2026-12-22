#include "layersync.hpp"

#include <qquickwindow.h>
#include <qsgtexture.h>
#include <qsgtextureprovider.h>

namespace caelestia::shell::components {

LayerSync::LayerSync(QQuickItem* parent)
    : QQuickItem(parent) {}

QQuickItem* LayerSync::source() const {
    return m_source;
}

void LayerSync::setSource(QQuickItem* source) {
    if (m_source == source)
        return;

    m_source = source;
    emit sourceChanged();
}

void LayerSync::itemChange(ItemChange change, const ItemChangeData& data) {
    if (change == ItemSceneChange) {
        QObject::disconnect(m_windowConnection);
        // Runs on the render thread while the GUI thread is blocked, so both sides are safe to access
        if (data.window)
            m_windowConnection = QObject::connect(
                data.window, &QQuickWindow::afterSynchronizing, this, &LayerSync::sync, Qt::DirectConnection);
    }

    QQuickItem::itemChange(change, data);
}

void LayerSync::sync() const {
    // Every frame, as layers are recreated when effects are toggled or resized
    if (parentItem())
        syncItem(parentItem());
    if (m_source)
        syncItem(m_source);
}

void LayerSync::syncItem(QQuickItem* item) {
    if (item->inherits("QQuickShaderEffectSource")) {
        const auto* const provider = item->textureProvider();
        const auto* const texture = provider ? provider->texture() : nullptr;
        // The signal is on a private class, hence the string based lookup. Only the item's own
        // connection is dropped: the provider's one is what marks dependent layers as dirty.
        if (texture && texture->metaObject()->indexOfSignal("updateRequested()") >= 0)
            QObject::disconnect(texture, SIGNAL(updateRequested()), item, SLOT(update()));
    }

    const auto children = item->childItems();
    for (auto* const child : children)
        syncItem(child);
}

} // namespace caelestia::shell::components
