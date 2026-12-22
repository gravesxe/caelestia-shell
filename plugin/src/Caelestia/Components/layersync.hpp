#pragma once

#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qquickitem.h>

namespace caelestia::shell::components {

// Fork: stops live layers and effects from rendering every change twice.
//
// When the content of a live layer changes, the frame being rendered already updates the layer,
// but Qt also schedules another frame. This drops that request for all layers below the parent
// item, plus `source` for a ShaderEffectSource that isn't in the item tree.
class LayerSync : public QQuickItem {
    Q_OBJECT
    QML_ELEMENT

    Q_PROPERTY(QQuickItem* source READ source WRITE setSource NOTIFY sourceChanged)

public:
    explicit LayerSync(QQuickItem* parent = nullptr);

    [[nodiscard]] QQuickItem* source() const;
    void setSource(QQuickItem* source);

signals:
    void sourceChanged();

protected:
    void itemChange(ItemChange change, const ItemChangeData& data) override;

private:
    void sync() const;
    static void syncItem(QQuickItem* item);

    QPointer<QQuickItem> m_source;
    QMetaObject::Connection m_windowConnection;
};

} // namespace caelestia::shell::components
