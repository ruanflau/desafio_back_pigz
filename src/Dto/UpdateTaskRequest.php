<?php

namespace App\Dto;

use Symfony\Component\Validator\Constraints as Assert;

/**
 * Corpo do PATCH /api/lists/{id}/tasks/{taskId}: envie só o que quer mudar.
 * {"done": true} conclui, {"done": false} reabre, {"title": "..."} renomeia.
 */
final class UpdateTaskRequest
{
    public function __construct(
        public readonly ?bool $done = null,

        #[Assert\NotBlank(message: 'O título não pode ficar vazio.', allowNull: true, normalizer: 'trim')]
        #[Assert\Length(max: 255, maxMessage: 'O título pode ter no máximo {{ limit }} caracteres.')]
        public readonly ?string $title = null,
    ) {
    }

    #[Assert\IsTrue(message: 'Envie "done" e/ou "title".')]
    public function isNotEmpty(): bool
    {
        return null !== $this->done || null !== $this->title;
    }
}
